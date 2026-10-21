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
    reads = @requests.select { |http| http.path == "/api/v3/contracts/123" }
    assert_equal 2, reads.size # Fresh evidence on confirmation, no persistent cache.
    reads.each do |http|
      assert_equal "GET", http.method
      assert_equal @configuration.authorization, http["Authorization"]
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
      { "id" => 456 }, { "id" => "123" }, { "id" => 123.0 }, { "id" => nil },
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

  test "malformed contract detail responses and transport failures fail closed without secrets" do
    [ {}, { "data" => nil }, { "data" => [] }, { "data" => "broker" } ].each do |response|
      @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts/123" ]] = ->(*) { Response.new(response) }
      assert_delivery_error(:invalid_response) { search_choice }
    end
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts/123" ]] = ->(*) { Response.new(@secret_key, status: 403) }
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
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts/456" ]] = ->(*) { Response.new("data" => @contract) }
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
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts/123" ]] = ->(*) { Response.new({}, status: 404) }
    assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    assert_delivery_error(:not_found) { @preparation.select(@request, token: token, owner: @owner) }
  end

  test "multiple compatible contracts or duplicate options remain ambiguous" do
    other = @contract.merge("id" => 456)
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts/456" ]] = ->(*) { Response.new("data" => other) }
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

  private

  def search_choice
    @preparation.search(@request, owner: @owner).fetch("choices").sole
  end
end
