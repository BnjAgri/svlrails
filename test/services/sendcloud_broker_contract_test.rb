require "test_helper"
require_relative "../support/sendcloud_http_fakes"

class SendcloudBrokerContractTest < ActiveSupport::TestCase
  include SendcloudHttpFakes
  self.use_transactional_tests = false

  setup do
    configure_http_fakes(contract_mode: "sendcloud", contract_id: nil)
    @option["functionalities"] = { "direct_contract_only" => false }
    @contract.merge!("type" => "broker", "state" => "validating", "is_default_per_carrier" => false,
      "name" => @secret_key, "client_id" => @public_key)
  end

  test "authenticated French Mondial Relay broker qualifies for preview without purchasing permission" do
    before = [ Order.count, OrderItem.count, CheckoutAttempt.count, StripeCheckoutAttempt.count, PromotionReservation.count ]
    # All HTTP is injected. Any attempt to create a real connection fails the test.
    Net::HTTP.stub(:new, ->(*) { raise "Real HTTP forbidden" }) do
      choice = search_choice
      snapshot = @preparation.select(@request, token: choice.fetch("selection_token"), owner: @owner)
      evidence = { "id" => 123, "type" => "broker", "state" => "validating", "country_code" => "FR", "carrier_code" => "mondial_relay" }
      assert_equal evidence, choice.fetch("sendcloud_contract")
      assert_equal evidence, snapshot.dig("service", "sendcloud_contract")
      assert snapshot.dig("service", "sendcloud_contract").frozen?
      assert_equal @configuration.profile_reference, snapshot.dig("service", "contract_reference")
      assert_equal false, snapshot["commercial_checkout_enabled"]
      assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckoutAccess.public! }
      [ @public_key, @secret_key, @configuration.authorization ].each { |secret| assert_not_includes snapshot.to_json, secret }
    end
    assert_equal before, [ Order.count, OrderItem.count, CheckoutAttempt.count, StripeCheckoutAttempt.count, PromotionReservation.count ]
    reads = contract_requests
    assert_equal 2, reads.size # Fresh evidence on confirmation, no persistent cache.
    reads.each do |http|
      assert_equal "GET", http.method
      assert_equal @configuration.authorization, http["Authorization"]
      assert_equal({ "page_size" => "100" }, URI.decode_www_form(http.uri.query).to_h)
    end
    @requests.select { |http| http.path == "/api/v3/shipping-options" }.each do |http|
      body = JSON.parse(http.body)
      assert_not body.key?("contract_id")
      assert_equal false, body["calculate_quotes"]
    end
    assert_not @requests.any? { |http| http.path.match?(/shipments|labels|parcels|orders/) }
  end

  test "active broker also qualifies without authorizing commercial checkout" do
    @contract["state"] = "active"
    assert_equal "active", search_choice.dig("sendcloud_contract", "state")
    assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckoutAccess.public! }
  end

  test "historical null contract remains accepted without contract lookup" do
    @option["contract"] = nil
    choice = search_choice
    assert_not choice.key?("sendcloud_contract")
    assert_not @requests.any? { |http| http.path.start_with?("/api/v3/contracts") }
  end

  test "personal subbroker foreign unidentified and unusable contracts remain refused" do
    original = @contract.deep_dup
    [ { "type" => "direct" }, { "type" => "subbroker" }, { "type" => nil },
      { "country_code" => "BE" }, { "country_code" => nil },
      { "carrier" => { "code" => "other" } }, { "carrier" => {} },
      { "id" => 456 },
      { "state" => "inactive" }, { "state" => "validation_failed" }, { "state" => "unknown" }, { "state" => nil } ].each do |override|
      @contract = original.merge(override)
      assert_empty @preparation.search(@request, owner: @owner).fetch("choices"), override.inspect
    end
  end

  test "inline option metadata never replaces authenticated contract evidence" do
    @option["contract"].merge!("type" => "broker", "state" => "active", "country_code" => "FR")
    @contract["type"] = "direct"
    assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    @contract = { "id" => 123, "carrier_code" => "mondial_relay" } # An option is not a Contracts v3 object.
    assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
  end

  test "malformed contract lists and transport failures fail closed without secrets" do
    [ {}, [], { "data" => nil }, { "data" => {} }, { "data" => "broker" },
      { "data" => [ nil ] }, { "data" => [ {} ] }, { "data" => [ @contract.merge("id" => "123") ] },
      { "data" => [ @contract.merge("id" => 123.0) ] }, { "data" => [ @contract.merge("id" => 0) ] } ].each do |response|
      @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = ->(*) { Response.new(response) }
      assert_delivery_error(:invalid_response) { search_choice }
    end
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = ->(*) { Response.new(@secret_key, status: 403) }
    error = assert_delivery_error(:access_denied) { search_choice }
    assert_not_includes error.full_message, @secret_key
    assert_nil error.cause
  end

  test "direct only missing or malformed functionality refuses broker before lookup" do
    [ nil, {}, { "direct_contract_only" => true }, { "direct_contract_only" => "false" } ].each do |functionalities|
      @option["functionalities"] = functionalities
      assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    end
    assert_not @requests.any? { |http| http.path.start_with?("/api/v3/contracts") }
  end

  test "another broker identity or a state change invalidates signed selection" do
    token = search_choice.fetch("selection_token")
    @contract["state"] = "active"
    assert_delivery_error(:stale_selection) { @preparation.select(@request, token: token, owner: @owner) }
    @contract["state"] = "validating"
    @contract["id"] = @option["contract"]["id"] = 456
    assert_delivery_error(:stale_selection) { @preparation.select(@request, token: token, owner: @owner) }
  end

  test "switching between null and broker requires a new selection" do
    token = search_choice.fetch("selection_token")
    @option["contract"] = nil
    assert_delivery_error(:stale_selection) { @preparation.select(@request, token: token, owner: @owner) }
    token = search_choice.fetch("selection_token")
    @option["contract"] = { "id" => 123 }
    assert_delivery_error(:stale_selection) { @preparation.select(@request, token: token, owner: @owner) }
  end

  test "revalidation refuses a changed contract type or an unavailable contract" do
    token = search_choice.fetch("selection_token")
    @contract["type"] = "direct"
    assert_delivery_error(:service_unavailable) { @preparation.select(@request, token: token, owner: @owner) }
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = ->(*) { Response.new({}, status: 404) }
    assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    assert_delivery_error(:not_found) { @preparation.select(@request, token: token, owner: @owner) }
  end

  test "multiple compatible contracts or duplicate options remain ambiguous" do
    other = @contract.merge("id" => 456)
    @contracts = [ @contract, other ]
    [ @option.deep_merge("contract" => { "id" => 456 }), @option.deep_dup ].each do |extra|
      @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/shipping-options" ]] = ->(*) { Response.new("data" => [ @option, extra ]) }
      assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    end
  end

  test "broker qualification does not bypass option service weight or contract shape checks" do
    original = @option.deep_dup
    [ { "code" => "mondial_relay:other" }, { "carrier" => { "code" => "other" } },
      { "contract" => { "id" => 123, "carrier_code" => "other" } },
      { "contract" => { "id" => "123" } }, { "contract" => {} },
      { "requirements" => { "is_service_point_required" => false } },
      { "weight" => original["weight"].merge("max" => { "value" => "0.8", "unit" => "kg" }) } ].each do |override|
      @option = original.merge(override)
      assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    end
  end

  test "list matches the exact broker among unrelated contracts without substitution" do
    @contracts = [ @contract.merge("id" => 456, "type" => "direct"),
      @contract.merge("id" => 789, "country_code" => "BE"), @contract ]
    assert_equal 123, search_choice.dig("sendcloud_contract", "id")
    assert_equal 1, contract_requests.size
    @contracts = @contracts.first(2)
    assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    @contracts = []
    assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
  end

  test "duplicate or conflicting records with the same ID are ambiguous" do
    [ @contract.deep_dup, @contract.merge("type" => "direct") ].each do |extra|
      @contracts = [ @contract, extra ]
      assert_delivery_error(:invalid_response) { search_choice }
    end
  end

  test "one list serves all points in a search and confirmation reads it afresh" do
    add_second_point
    choices = @preparation.search(@request, owner: @owner).fetch("choices")
    assert_equal 2, choices.size
    assert_equal 1, contract_requests.size
    snapshot = @preparation.select(@request, token: choices.first.fetch("selection_token"), owner: @owner)
    assert_equal "validating", snapshot.dig("service", "sendcloud_contract", "state")
    assert_equal 2, contract_requests.size
  end

  test "failed list is not retried for each point or replaced by a different contract" do
    add_second_point
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = ->(*) { Response.new({}, status: 404) }
    assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    assert_equal 1, contract_requests.size
    assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    assert_equal 2, contract_requests.size # Failure is scoped to a single search.
  end

  test "explicit direct contract remains pinned and performs no list lookup" do
    configure_http_fakes
    choice = search_choice
    assert_not choice.key?("sendcloud_contract")
    assert_empty contract_requests
  end

  test "documented next and prev Link cursors allow an exact match on a later page" do
    cursor = "cD0xMjM=+"
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = lambda do |http|
      params = URI.decode_www_form(http.uri.query).to_h
      if params["cursor"].nil?
        Response.new("data" => [ @contract.merge("id" => 456) ], headers: { "link" => contract_link(cursor) })
      else
        assert_equal cursor, params.fetch("cursor")
        Response.new("data" => [ @contract ], headers: { "link" => contract_link("cj0xJnA9NDU2", relation: "prev") })
      end
    end
    assert_equal 123, search_choice.dig("sendcloud_contract", "id")
    assert_equal 2, contract_requests.size
    assert contract_requests.all? { |http| http.uri.host == "panel.sendcloud.sc" && http.uri.path == "/api/v3/contracts" }
  end

  test "match on first page is refused when a later page duplicates its identity" do
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = lambda do |http|
      headers = URI.decode_www_form(http.uri.query).to_h.key?("cursor") ? {} : { "link" => contract_link("second") }
      Response.new("data" => [ @contract ], headers: headers)
    end
    assert_delivery_error(:invalid_response) { search_choice }
    assert_equal 2, contract_requests.size
  end

  test "truncated list beyond the page limit is refused even with an early match" do
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = lambda do |http|
      page = URI.decode_www_form(http.uri.query).to_h.fetch("cursor", "0").to_i
      Response.new("data" => [ @contract.merge("id" => 123 + page) ], headers: { "link" => contract_link((page + 1).to_s) })
    end
    assert_delivery_error(:invalid_response) { search_choice }
    assert_equal Delivery::SendcloudRelay::MAX_CONTRACT_PAGES, contract_requests.size
  end

  test "looping cursors empty intermediate pages and oversized pages are refused" do
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = lambda do |http|
      id = URI.decode_www_form(http.uri.query).to_h.key?("cursor") ? 456 : 123
      Response.new("data" => [ @contract.merge("id" => id) ], headers: { "link" => contract_link("repeat") })
    end
    assert_delivery_error(:invalid_response) { search_choice }
    assert_equal 2, contract_requests.size
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = ->(*) { Response.new("data" => [], headers: { "link" => contract_link("next") }) }
    assert_delivery_error(:invalid_response) { search_choice }
    @contracts = (1..101).map { |id| @contract.merge("id" => id) }
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = ->(*) { Response.new("data" => @contracts) }
    assert_delivery_error(:invalid_response) { search_choice }
  end

  test "untrusted malformed or ambiguous pagination never changes endpoint or leaks values" do
    valid = contract_link("next")
    [ "", "next", valid.sub("https:", "http:"), valid.sub("panel.sendcloud.sc", "other.example.test"),
      valid.sub("panel.sendcloud.sc", "user@panel.sendcloud.sc"), valid.sub("/contracts/", "/shipments/"),
      valid.sub("?cursor=next", "?cursor=next&cursor=other"), valid.sub("?cursor=next", "?other=next"),
      valid.sub("page_size=100", "page_size=200"), valid.sub("?cursor=next", "?cursor="),
      valid.sub(">; rel=", "#fragment>; rel="), valid + ", " + valid, valid + ",", "x" * 4097,
      contract_link(@secret_key).sub("/contracts/", "/labels/") ].each do |link|
      @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = ->(*) { Response.new("data" => [ @contract ], headers: { "link" => link }) }
      error = assert_delivery_error(:invalid_response) { search_choice }
      assert_nil error.cause
      assert_not_includes error.full_message, @secret_key
    end
    assert_equal 15, contract_requests.size
    assert_not @requests.any? { |http| http.uri.host == "other.example.test" || http.path.match?(/contracts\/|shipments|labels/) }
  end

  test "HTTP and network failures on any page refuse partial proof without exposing response bodies" do
    [ [ Response.new(@secret_key, status: 401), :authentication_failed ],
      [ Response.new(@secret_key, status: 500), :upstream_error ],
      [ Net::ReadTimeout.new(@secret_key), :network_error ] ].each do |failure, code|
      @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = lambda do |http|
        if URI.decode_www_form(http.uri.query).to_h.key?("cursor")
          failure
        else
          Response.new("data" => [ @contract ], headers: { "link" => contract_link("next") })
        end
      end
      error = assert_delivery_error(code) { search_choice }
      assert_nil error.cause
      assert_not_includes error.full_message, @secret_key
    end
    assert_equal 6, contract_requests.size
  end

  private

  def contract_requests
    @requests.select { |http| http.uri.path == "/api/v3/contracts" }
  end

  def contract_link(cursor, relation: "next")
    query = URI.encode_www_form(cursor: cursor, page_size: 100)
    "<https://panel.sendcloud.sc/api/v3/contracts/?#{query}>; rel=\"#{relation}\""
  end

  def add_second_point
    points = [ @point, @point.merge("id" => "000043", "carrier_service_point_id" => "MR-000043") ]
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points" ]] = ->(*) { Response.new(listing.deep_merge("data" => { "results" => points })) }
    @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/service-points/000043/check-availability" ]] = ->(*) { Response.new("data" => { "is_available" => true }) }
  end

  def search_choice
    @preparation.search(@request, owner: @owner).fetch("choices").sole
  end
end
