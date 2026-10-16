require "test_helper"
require_relative "../support/sendcloud_http_fakes"

class SendcloudParcelDiagnosticTest < ActiveSupport::TestCase
  include SendcloudHttpFakes
  self.use_transactional_tests = false

  setup do
    configure_http_fakes
    @option.merge!("contract" => nil, "functionalities" => { "direct_contract_only" => false, "last_mile" => "service_point" },
      "max_dimensions" => { "length" => "64", "width" => "40", "height" => "38", "unit" => "cm" })
    @option["requirements"]["fields"] = [ "to_telephone" ]
    @diagnostic = Delivery::SendcloudParcelDiagnostic.new(configuration: @configuration, shipping: @shipping)
    @route = { from_postcode: "84210", from_city: "Pernes-les-Fontaines", to_postcode: "75007", to_city: "Paris" }
  end

  test "provisional profile only consults shipping options and cannot configure operational selection" do
    counts = [ Order.count, OrderItem.count, CheckoutAttempt.count, StripeCheckoutAttempt.count, PromotionReservation.count ]
    configure_http_fakes(weight_grams: nil, parcel_validation_reference: nil)
    @option["functionalities"] = { "direct_contract_only" => false, "last_mile" => "service_point" }
    @option["requirements"]["fields"] = []
    @diagnostic = Delivery::SendcloudParcelDiagnostic.new(configuration: @configuration, shipping: @shipping)
    result = @diagnostic.call(**@route)
    assert_equal "DUO_POTS_250G", result["profile"]
    assert_equal "provisional", result["profile_status"]
    assert_equal false, result["eligibility_verified"]
    assert_equal false, result["commercial_selection_enabled"]
    assert_equal 1, @requests.size
    request = @requests.sole
    assert_equal [ "POST", "/api/v3/shipping-options" ], [ request.method, request.path ]
    body = JSON.parse(request.body)
    assert_equal false, body["calculate_quotes"]
    assert_equal({ "value" => "700", "unit" => "g" }, body.dig("parcels", 0, "weight"))
    assert_equal({ "length" => "28", "width" => "24", "height" => "5", "unit" => "cm" }, body.dig("parcels", 0, "dimensions"))
    assert_equal %w[calculate_quotes carrier_code from_address parcels to_address], body.keys.sort
    assert_equal "75007", body.dig("to_address", "postal_code")
    assert_not @configuration.parcel_configured?
    assert_delivery_error(:parcel_not_configured) { @preparation.search(@request, owner: @owner) }
    assert_equal 1, @requests.size
    assert_equal counts, [ Order.count, OrderItem.count, CheckoutAttempt.count, StripeCheckoutAttempt.count, PromotionReservation.count ]
  end

  test "summaries retain useful restrictions but omit secrets contracts quotes names and raw messages" do
    @option["name"] = @public_key
    @option["contract"] = { "id" => 123, "name" => @secret_key, "client_id" => @secret_key }
    @option["quotes"] = [ { "secret" => @secret_key } ]
    result = @diagnostic.call(**@route)
    option = result["shipping_options"].sole
    assert_equal "mondial_relay:test-relay", option["code"]
    assert_equal "present", option["contract_status"]
    assert_equal 123, option["contract_id"]
    assert_equal true, option["weight_compatible"]
    assert_equal true, option["dimensions_compatible"]
    assert_equal true, option["service_point_required"]
    assert_equal [ "to_telephone" ], option["required_fields"]
    [ @public_key, @secret_key, @configuration.authorization, "quotes", "client_id" ].each do |value|
      assert_not_includes result.to_json, value
    end
  end

  test "null and absent contracts and unknown dimensions never prove eligibility" do
    [ @option.merge("contract" => nil), @option.except("contract"), @option.merge("contract" => @secret_key) ].each_with_index do |option, index|
      option["max_dimensions"] = { "length" => "0.00", "width" => "0.00", "height" => "0.00", "unit" => "cm" }
      @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/shipping-options" ]] = ->(*) { Response.new("data" => [ option ]) }
      result = @diagnostic.call(**@route)
      assert_equal %w[null missing invalid][index], result["shipping_options"].sole["contract_status"]
      assert_nil result["shipping_options"].sole["dimensions_compatible"]
      assert_equal false, result["eligibility_verified"]
      assert_not_includes result.to_json, @secret_key
    end
  end

  test "returned options preserve excluded weight dimensions and direct contract restrictions" do
    @option["weight"]["max"]["value"] = "0.700"
    @option["max_dimensions"]["height"] = "4"
    @option["functionalities"]["direct_contract_only"] = true
    option = @diagnostic.call(**@route)["shipping_options"].sole
    assert_equal false, option["weight_compatible"]
    assert_equal false, option["dimensions_compatible"]
    assert_equal true, option["direct_contract_only"]
  end

  test "missing route and malformed response are refused without sensitive exception causes" do
    assert_delivery_error(:diagnostic_route_missing) { @diagnostic.call(**@route.merge(to_postcode: nil)) }
    assert_empty @requests
    [ { "data" => [ @option.merge("code" => @secret_key) ] },
      { "data" => [ @option.merge("requirements" => { "fields" => [ @secret_key ] }) ] },
      { "data" => [ @option.merge("weight" => @secret_key) ] }, { "data" => {} } ].each do |response|
      @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/shipping-options" ]] = ->(*) { Response.new(response) }
      error = assert_delivery_error(:invalid_response) { @diagnostic.call(**@route) }
      assert_nil error.cause
      assert_not_includes error.full_message, @secret_key
    end
  end

  test "empty or context dependent API results never synthesize an eligible option" do
    [ [], nil ].each do |options|
      @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/shipping-options" ]] = ->(*) { Response.new("data" => options, "message" => @secret_key) }
      result = @diagnostic.call(**@route)
      assert_equal options.nil?, result["options_need_context"]
      options.nil? ? assert_nil(result["shipping_options"]) : assert_equal(options, result["shipping_options"])
      assert_equal false, result["eligibility_verified"]
      assert_not_includes result.to_json, @secret_key
    end
  end
end
