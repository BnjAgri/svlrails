require "test_helper"
require_relative "../support/sendcloud_http_fakes"

class SendcloudDeliveryTest < ActiveSupport::TestCase
  include SendcloudHttpFakes
  self.use_transactional_tests = false

  setup { configure_http_fakes }

  test "search and selection use HTTP v3 revalidation and preserve 21L frozen contracts" do
    before = [ Order.count, OrderItem.count, CheckoutAttempt.count, StripeCheckoutAttempt.count, PromotionReservation.count ]
    choices = @preparation.search(@request, owner: @owner)
    choice = choices.fetch("choices").sole
    assert_equal "000042", choice.fetch("reference")
    assert_equal "2 rue Fictive", choice.fetch("street")
    snapshot = @preparation.select(@request, token: choice.fetch("selection_token"), owner: @owner)
    assert_equal false, snapshot["test_data"]
    assert_equal false, snapshot["commercial_checkout_enabled"]
    assert_equal "21L-selection-v1", snapshot["snapshot_version"]
    assert_equal "000042", snapshot.dig("service", "reference")
    assert_equal "1 rue Fictive", snapshot.dig("search_address", "street")
    assert snapshot.frozen?
    assert_equal before, [ Order.count, OrderItem.count, CheckoutAttempt.count, StripeCheckoutAttempt.count, PromotionReservation.count ]
    assert_equal 1, @requests.count { |http| http.method == "GET" && http.path == "/api/v3/service-points/000042" }
    assert_equal 2, @requests.count { |http| http.method == "POST" && http.path.end_with?("check-availability") }
  end

  test "search skips an IGN unrecognized point and preserves a following valid point" do
    invalid_point = @point.deep_dup
    invalid_point["id"] = "000041"
    invalid_point["address"]["house_number"] = "99"
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points" ]] = lambda do |*|
      Response.new(listing.deep_merge("data" => { "results" => [ invalid_point, @point ] }))
    end
    reject_ign_query_starting_with("99 ")

    listing = @preparation.search(@request, owner: @owner)
    choice = listing.fetch("choices").sole
    assert_equal "000042", choice.fetch("reference")
    assert_equal "2 rue Fictive", choice.fetch("street")
    assert @requests.none? { |request| request.path.include?("000041") }
    snapshot = @preparation.select(@request, token: choice.fetch("selection_token"), owner: @owner)
    assert_equal "000042", snapshot.dig("service", "reference")
  end

  test "map uses verified IGN geometry and Sendcloud position without changing the signed selection" do
    @handlers[[ "GET", "data.geopf.fr", "/geocodage/search" ]] = lambda do |request|
      query = URI.decode_www_form(request.uri.query).to_h.fetch("q")
      data = geocoded(query.start_with?("2 ") ? "2 rue Fictive" : "1 rue Fictive")
      data.fetch("features").sole["geometry"] = { "type" => "Point", "coordinates" => [ 4.805, 43.947 ] }
      Response.new(data)
    end
    @point["position"] = { "latitude" => 43.951, "longitude" => 4.798 }
    results = @preparation.search(@request, owner: @owner)
    assert_equal({ "latitude" => 43.947, "longitude" => 4.805 }, results.fetch("map_origin"))
    choice = results.fetch("choices").sole
    assert_equal @point["position"], choice.fetch("position")

    @point["position"]["longitude"] = 220
    snapshot = @preparation.select(@request, token: choice.fetch("selection_token"), owner: @owner)
    assert_equal "000042", snapshot.dig("service", "reference")
    assert_nil snapshot.dig("service", "position")
    assert_nil snapshot.dig("search_address", "position")

    results = @preparation.search(@request, owner: @owner)
    assert_nil results.fetch("choices").sole["position"]
  end

  test "search returns an empty list when every point is IGN unrecognized" do
    @point["address"]["house_number"] = "99"
    second_point = @point.merge("id" => "000043")
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points" ]] = lambda do |*|
      Response.new(listing.deep_merge("data" => { "results" => [ @point, second_point ] }))
    end
    reject_ign_query_starting_with("99 ")

    listing = @preparation.search(@request, owner: @owner)
    assert_empty listing.fetch("choices")
    assert_equal 3, @requests.count { |request| request.uri.host == "data.geopf.fr" }
    assert @requests.none? { |request| request.method == "POST" }
  end

  test "search still rejects an IGN unrecognized customer address before Sendcloud lookup" do
    reject_ign_query_starting_with("1 ")

    assert_delivery_error(:invalid_address) { @preparation.search(@request, owner: @owner) }
    assert_equal 1, @requests.size
    assert_equal "data.geopf.fr", @requests.sole.uri.host
  end

  test "a Locker quote validates the search address separately from the point address" do
    @point["general_shop_type"] = "locker"
    @option["code"] = @configuration.locker_shipping_option_code
    selection, token = @preparation.select_pickup(@request, reference: "000042", owner: @owner)
    assert token.present?
    assert_equal "1 rue Fictive", selection.dig("search_address", "street")
    assert_equal [ "locker", "2 rue Fictive" ], selection.fetch("service").values_at("kind", "street")
    quote_request = @requests.find { |request| request.path == "/api/v3/shipping-options" }
    assert_equal "2 rue Fictive", JSON.parse(quote_request.body).dig("to_address", "address_line_1")

    @requests.clear
    reject_ign_query_starting_with("2 ")
    error = assert_delivery_error(:invalid_pickup_address) do
      @preparation.select_pickup(@request, reference: "000042", owner: @owner)
    end
    assert_equal :no_reliable_candidate, error.reason
    assert @requests.any? { |request| request.path == "/api/v3/service-points/000042" }
    assert @requests.none? { |request| request.method == "POST" }

    @requests.clear
    reject_ign_query_starting_with("1 ")
    error = assert_delivery_error(:invalid_address) do
      @preparation.select_pickup(@request, reference: "000042", owner: @owner)
    end
    assert_equal :no_reliable_candidate, error.reason
    assert_equal "data.geopf.fr", @requests.sole.uri.host
  end

  test "authentication stays server side and all requests have verified TLS and bounded transport" do
    listing = @preparation.search(@request, owner: @owner)
    @requests.each do |http|
      if http.uri.host == "data.geopf.fr"
        assert_nil http["Authorization"]
      else
        assert_equal @configuration.authorization, http["Authorization"]
      end
      assert_not_includes http.uri.to_s, @secret_key
      assert_equal "https", http.uri.scheme
    end
    @connections.each do |http|
      assert_equal true, http.use_ssl
      assert_equal OpenSSL::SSL::VERIFY_PEER, http.verify_mode
      assert_equal [ 3, 5, 3, 0 ], [ http.open_timeout, http.read_timeout, http.write_timeout, http.max_retries ]
    end
    [ listing.to_json, @configuration.inspect, @provider.inspect, @points.inspect ].each do |text|
      assert_not_includes text, @public_key
      assert_not_includes text, @secret_key
      assert_not_includes text, @configuration.authorization
    end
  end

  test "availability and option checks are consultation POSTs without quotes labels or insurance" do
    @preparation.search(@request, owner: @owner)
    option_request = @requests.find { |http| http.path == "/api/v3/shipping-options" }
    body = JSON.parse(option_request.body)
    assert_equal false, body["calculate_quotes"]
    assert_equal({ "id" => "000042" }, body["to_service_point"])
    assert_equal({ "value" => "800", "unit" => "g" }, body.dig("parcels", 0, "weight"))
    assert_equal "mondial_relay:test-relay", body["shipping_option_code"]
    assert_not @requests.any? { |http| http.path.match?(/shipments|labels|parcels|orders/) }
    assert_not_includes body.to_json, "insured"
    assert_not_includes body.to_json, "price"
  end

  test "closed expired unavailable or non Mondial Relay points cannot be selected" do
    token = @preparation.search(@request, owner: @owner).fetch("choices").sole.fetch("selection_token")
    [ { "is_expired" => true }, { "is_open_tomorrow" => false }, { "general_shop_type" => "unknown" },
      { "carrier" => { "code" => "other" } }, { "address" => @point["address"].merge("country_code" => "BE") } ].each do |override|
      original = @point
      @point = original.merge(override)
      assert_delivery_error(:service_unavailable) { @preparation.select(@request, token: token, owner: @owner) }
      @point = original
    end
    @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/service-points/000042/check-availability" ]] = ->(*) { Response.new("data" => { "is_available" => false }) }
    assert_delivery_error(:service_unavailable) { @preparation.select(@request, token: token, owner: @owner) }
  end

  test "unknown relay and HTTP failures are explicit and never expose response secrets" do
    [ [ 401, :authentication_failed ], [ 403, :access_denied ], [ 404, :not_found ], [ 429, :rate_limited ], [ 500, :upstream_error ], [ 503, :upstream_error ] ].each do |status, code|
      @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points/000042" ]] = ->(*) { Response.new(@secret_key, status: status) }
      error = assert_delivery_error(code) { @provider.verify(address: { "country_code" => "FR" }, country_code: "FR", reference: "000042") }
      assert_not_includes error.full_message, @secret_key
      assert_nil error.cause
    end
  end

  test "forged identifiers wrong returned identity and duplicate ids fail closed" do
    [ "../labels", "https://example.test", "42?access_token=x", "42/shipments", [ "42" ], 1.5 ].each do |reference|
      assert_delivery_error(:invalid_response) { @provider.verify(address: { "country_code" => "FR" }, country_code: "FR", reference: reference) }
    end
    assert_empty @requests
    @point["id"] = "42"
    assert_delivery_error(:invalid_response) { @provider.verify(address: { "country_code" => "FR" }, country_code: "FR", reference: "000042") }
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points" ]] = ->(*) { Response.new("data" => { "results" => [ @point, @point ], "geocoding" => { "status" => "matched", "precision" => "street" } }) }
    assert_delivery_error(:invalid_response) { @preparation.search(@request, owner: @owner) }
  end

  test "browser changes and token forgery are refused before any detail request" do
    token = @preparation.search(@request, owner: @owner).fetch("choices").sole.fetch("selection_token")
    before = @requests.size
    assert_delivery_error(:stale_selection) { @preparation.select(@request, token: token + "x", owner: @owner) }
    @request.street = "99 rue Autre"
    assert_delivery_error(:stale_selection) { @preparation.select(@request, token: token, owner: @owner) }
    assert_equal before, @requests.size
  end

  test "missing parcel dimensions weight option contract or validation keeps selection blocked before HTTP" do
    (Delivery::SendcloudConfiguration::PARCEL_FIELDS - [ "contract_mode" ]).each do |field|
      configure_http_fakes(**{ field.to_sym => nil })
      assert_delivery_error(:parcel_not_configured) { @preparation.search(@request, owner: @owner) }
      assert_empty @requests
    end
  end

  test "missing credentials keeps default wiring explicitly unconfigured" do
    configuration = Delivery::SendcloudConfiguration.new
    assert_not configuration.configured?
    assert_delivery_error(:not_configured) { configuration.authorization }
    Delivery::SendcloudConfiguration.stub(:load, configuration) do
      assert_delivery_error(:not_configured) { Delivery::Preparation.build.search(@request, owner: @owner) }
    end
    assert_empty @requests
  end

  test "factory connects both modes but refuses a missing home option" do
    Delivery::SendcloudConfiguration.stub(:load, @configuration) do
      Delivery::SendcloudRelay.stub(:new, @provider) do
        service = Delivery::Preparation.build(configuration: @configuration)
        token = service.search(@request, owner: @owner).fetch("choices").sole.fetch("selection_token")
        assert_equal "000042", service.select(@request, token: token, owner: @owner).dig("service", "reference")
        @request.mode = "home"
        assert_delivery_error(:service_unavailable) { service.search(@request, owner: @owner) }
      end
    end
  end

  test "option mismatches missing contract weight exclusions and availability response errors block selection" do
    [ @option.merge("code" => "mondial_relay:other"), @option.deep_merge("contract" => { "id" => 999 }),
      @option.deep_merge("requirements" => { "is_service_point_required" => false }),
      @option.deep_merge("weight" => { "max" => { "value" => "0.8", "unit" => "kg" } }) ].each do |option|
      @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/shipping-options" ]] = ->(*) { Response.new("data" => [ option ]) }
      assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    end
    @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/service-points/000042/check-availability" ]] = ->(*) { Response.new("data" => { "is_available" => "true" }) }
    assert_delivery_error(:invalid_response) { @preparation.search(@request, owner: @owner) }
  end

  test "diagnostics can read the integration without a parcel and never assert eligibility" do
    configure_http_fakes(weight_grams: nil)
    result = @provider.diagnostics
    assert_equal "accepted", result["connection"]
    assert_equal false, result["parcel_configured"]
    assert_equal [ "mondial_relay" ], result["returned_carriers"]
    assert_equal 2, @requests.size
    assert_equal "GET", @requests.first.method
    assert_equal "/api/v3/service-points", @requests.first.uri.path
    assert_equal [ { "code" => "mondial_relay:test-relay", "contract_status" => "present", "contract_id" => "123" } ], result["shipping_options"]
    assert_equal false, result["eligibility_verified"]
    assert_equal({ "carrier_code" => "mondial_relay", "calculate_quotes" => false }, JSON.parse(@requests.last.body))
  end

  test "diagnostics preserve codes and distinguish present null missing and malformed contracts" do
    options = [ @option, @option.merge("contract" => nil), @option.except("contract"),
      @option.merge("contract" => @secret_key), @option.merge("contract" => { "id" => @secret_key }) ]
    options = options.each_with_index.map { |option, i| option.merge("code" => "mondial_relay:test-#{i}", "name" => @public_key) }
    @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/shipping-options" ]] = ->(*) { Response.new("data" => options, "message" => @secret_key) }

    result = @provider.diagnostics
    assert_equal options.pluck("code"), result["shipping_options"].pluck("code")
    assert_equal %w[present null missing invalid invalid], result["shipping_options"].pluck("contract_status")
    assert_equal [ "123", nil, nil, nil, nil ], result["shipping_options"].pluck("contract_id")
    assert_equal false, result["eligibility_verified"]
    [ @public_key, @secret_key, @configuration.authorization ].each { |secret| assert_not_includes result.to_json, secret }
  end

  test "malformed contracts cannot become valid contract identifiers" do
    [ [], true, 123, "123", {}, { "id" => nil }, { "id" => "123" }, { "id" => 1.2 },
      { "id" => 0 }, { "id" => -1 }, { "id" => 123, "carrier_code" => "other" } ].each do |contract|
      @option["contract"] = contract
      diagnostic = @provider.diagnostics
      assert_equal "invalid", diagnostic["shipping_options"].sole["contract_status"]
      assert_nil diagnostic["shipping_options"].sole["contract_id"]
      assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    end
  end

  test "direct contract never falls back to Sendcloud rates or crashes on missing contract" do
    [ @option.merge("contract" => nil), @option.except("contract") ].each do |option|
      @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/shipping-options" ]] = ->(*) { Response.new("data" => [ option ]) }
      assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    end
  end

  test "explicit Sendcloud rates allow a null contract with all relay and parcel checks" do
    configure_http_fakes(contract_mode: "sendcloud", contract_id: nil)
    @option["contract"] = nil
    @option["functionalities"] = { "direct_contract_only" => false }
    choices = @preparation.search(@request, owner: @owner).fetch("choices")
    token = choices.sole.fetch("selection_token")
    snapshot = @preparation.select(@request, token: token, owner: @owner)
    assert_equal "000042", snapshot.dig("service", "reference")
    assert_equal false, snapshot["commercial_checkout_enabled"]
    bodies = @requests.select { |http| http.path == "/api/v3/shipping-options" }.map { |http| JSON.parse(http.body) }
    assert_equal 2, bodies.size
    bodies.each do |body|
      assert_not body.key?("contract_id")
      assert_equal false, body["calculate_quotes"]
      assert_equal @configuration.parcel, body["parcels"].sole
      assert_equal @configuration.shipping_option_code, body["shipping_option_code"]
    end
  end

  test "Sendcloud rates refuse unidentified or personal contracts and require permission for non direct contracts" do
    configure_http_fakes(contract_mode: "sendcloud", contract_id: nil)
    base = @option.merge("contract" => nil, "functionalities" => { "direct_contract_only" => false })
    [ base.except("contract"), base.merge("contract" => { "id" => 123 }), base.merge("contract" => @secret_key),
      base.except("functionalities"), base.merge("functionalities" => nil),
      base.merge("functionalities" => {}), base.merge("functionalities" => { "direct_contract_only" => true }),
      base.merge("functionalities" => { "direct_contract_only" => "false" }),
      base.deep_merge("weight" => { "max" => { "value" => "0.8", "unit" => "kg" } }),
      base.deep_merge("requirements" => { "is_service_point_required" => false }) ].each do |option|
      @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/shipping-options" ]] = ->(*) { Response.new("data" => [ option ]) }
      assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    end
  end

  test "mixed options match only the explicitly configured contract and reject duplicate eligibility" do
    base = @option.deep_dup
    options = [ base.merge("contract" => nil), base.except("contract"), base.merge("contract" => @secret_key), base ]
    @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/shipping-options" ]] = ->(*) { Response.new("data" => options) }
    assert_equal 1, @preparation.search(@request, owner: @owner).fetch("choices").size
    options << base.deep_dup
    assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
  end

  test "contract mode must be configured consistently and never bypasses the parcel guard" do
    [ { contract_mode: "unknown" }, { contract_mode: "sendcloud" },
      { contract_mode: "sendcloud", contract_id: nil, weight_grams: nil },
      { contract_mode: "sendcloud", contract_id: nil, parcel_validation_reference: nil } ].each do |configuration|
      configure_http_fakes(**configuration)
      assert_delivery_error(:parcel_not_configured) { @preparation.search(@request, owner: @owner) }
      assert_empty @requests
    end
  end

  test "switching contract mode invalidates a previously signed selection" do
    token = @preparation.search(@request, owner: @owner).fetch("choices").sole.fetch("selection_token")
    configure_http_fakes(contract_mode: "sendcloud", contract_id: nil)
    @option["contract"] = nil
    @option["functionalities"] = { "direct_contract_only" => false }
    assert_delivery_error(:stale_selection) { @preparation.select(@request, token: token, owner: @owner) }
  end

  test "incorrect JSON shapes and partially resolved Sendcloud geocoding are refused" do
    [ [], { "data" => nil }, { "data" => { "results" => [], "geocoding" => { "status" => "partially_matched", "precision" => "postal_code" } } } ].each do |response|
      @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points" ]] = ->(*) { Response.new(response) }
      assert_raises(Delivery::Preparation::Error) { @preparation.search(@request, owner: @owner) }
    end
  end

  test "changing the verified parcel profile invalidates an already signed selection" do
    token = @preparation.search(@request, owner: @owner).fetch("choices").sole.fetch("selection_token")
    configure_http_fakes(weight_grams: "900")
    assert_delivery_error(:stale_selection) { @preparation.select(@request, token: token, owner: @owner) }
  end

  test "malformed upstream timestamp errors never reveal raw response values through causes" do
    @point["next_open_at"] = @secret_key
    error = assert_delivery_error(:invalid_response) { @preparation.search(@request, owner: @owner) }
    assert_nil error.cause
    assert_not_includes error.full_message, @secret_key
  end

  test "disabling the carrier for the integration after search prevents selection" do
    token = @preparation.search(@request, owner: @owner).fetch("choices").sole.fetch("selection_token")
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points" ]] = ->(*) { Response.new("data" => { "results" => [] }) }
    assert_delivery_error(:service_unavailable) { @preparation.select(@request, token: token, owner: @owner) }
    query = URI.decode_www_form(@requests.last.uri.query).to_h
    assert_equal "MR-000042", query.fetch("carrier_service_point_id")
    assert_equal "true", query.fetch("use_integration_carriers")
  end

  private

  def reject_ign_query_starting_with(prefix)
    key = [ "GET", "data.geopf.fr", "/geocodage/search" ]
    original = @handlers.fetch(key)
    @handlers[key] = lambda do |request|
      query = URI.decode_www_form(request.uri.query).to_h.fetch("q")
      query.start_with?(prefix) ? Response.new("type" => "FeatureCollection", "features" => []) : original.call(request)
    end
  end
end
