require "test_helper"
require "minitest/mock"
require_relative "../support/delivery_checkout_22e1_helpers"

class DeliveryCheckout22e1Test < ActiveSupport::TestCase
  include DeliveryCheckout22e1Helpers
  self.use_transactional_tests = false
  setup { setup_delivery_checkout }
  teardown { cleanup_commercial_checkout }

  test "simple continental relay order preserves the selected point and shipping snapshots through import" do
    basket("SVL-PAIL-S100" => 1)
    @order = quote_and_create
    assert_equal [ 1750, 390, 2140 ], @order.attributes.values_at("subtotal_cents", "shipping_cents", "total_cents")
    body = paid_import
    assert_equal "000042", body.dig("service_point_details", "id")
    assert_equal "Mondial Relay Point Relais", body.dig("shipping_details", "delivery_indicator")
    assert_equal "0600000000", body.dig("shipping_address", "phone_number")
    assert_equal "2 rue Fictive", body.dig("shipping_address", "address_line_1")
    assert_equal "Relais fictif HTTP", @order.delivery_snapshot.dig("selection", "service", "name")
    assert_equal "2 rue Fictive", @order.delivery_snapshot.dig("selection", "service", "street")
    assert_equal "000042", @order.delivery_snapshot["relay_reference"]
    assert_equal 550, @order.order_items.sole.tax_rate_bps
    assert_equal 150, body.dig("shipping_details", "measurement", "weight", "value")
  end

  test "Duo relay delivery is free and parcel measurement survives catalogue edits" do
    @order = quote_and_create
    assert_equal [ 7900, 0 ], [ @order.total_cents, @order.shipping_cents ]
    @catalogue.fetch("SVL-PAIL-P250").update!(price_cents: 100, shipping_weight_grams: 450)
    body = paid_import
    assert_equal 79.0, body.dig("payment_details", "total_price", "value")
    assert_equal 620, body.dig("shipping_details", "measurement", "weight", "value")
    assert_equal({ "length" => 24, "width" => 28, "height" => 5, "unit" => "cm" }, body.dig("shipping_details", "measurement", "dimension"))
  end

  test "orders created before the point address was saved remain importable" do
    @order = quote_and_create
    snapshot = @order.delivery_snapshot.deep_dup
    snapshot["selection"]["snapshot_version"] = "21L-selection-v1"
    Order.where(id: @order.id).update_all(delivery_snapshot: snapshot, shipping_address: "1 rue Fictive")
    @order.reload

    body = paid_import
    assert_equal "000042", body.dig("service_point_details", "id")
    assert_equal "1 rue Fictive", body.dig("shipping_address", "address_line_1")
  end

  test "a discount under sixty euros restores paid relay delivery" do
    @promotion.update!(fixed_amount_cents: 1901)
    @order = quote_and_create(promotion: true)
    assert_equal [ 1901, 390, 6389 ], @order.attributes.values_at("discount_cents", "shipping_cents", "total_cents")
    payload = checkout.prepare!.request_payload
    assert_equal({ "enabled" => false }, payload["automatic_tax"])
    assert_equal 6389, @order.total_cents
    assert_equal @order.total_cents, @order.tax_breakdown.sum { |group| group.fetch("total_excl_tax_cents") + group.fetch("tax_cents") }
  end

  test "Corsica 2A Home uses Mondial Relay without a fictitious point and keeps the same TTC" do
    destination("2A", mode: "home")
    @order = quote_and_create
    assert_equal [ 7900, 890, 8790 ], @order.attributes.values_at("subtotal_cents", "shipping_cents", "total_cents")
    assert_equal 210, @order.order_items.sole.tax_rate_bps
    assert_equal 210, @order.delivery_snapshot["tax_rate_bps"]
    assert_includes @order.fiscal_snapshot["reference"], "corsica"
    assert_nil @order.delivery_snapshot["relay_reference"]
    body = paid_import
    assert_nil body["service_point_details"]
    assert_equal "Mondial Relay Domicile", body.dig("shipping_details", "delivery_indicator")
    assert_equal "20000", body.dig("shipping_address", "postal_code")
    assert_equal "1 rue Fictive", body.dig("shipping_address", "address_line_1")
    assert_equal 87.9, body.dig("payment_details", "total_price", "value")
    @requests.select { |request| request.path == "/api/v3/shipping-options" }.each do |request|
      payload = JSON.parse(request.body)
      assert_nil payload["to_service_point"]
      assert_equal Delivery::SendcloudConfiguration::HOME_OPTION, payload["shipping_option_code"]
      assert_equal false, payload["calculate_quotes"]
    end
  end

  test "Corsica 2B Locker preserves its exact identity and territorial tax" do
    destination("2B", locker: true)
    @order = quote_and_create
    assert_equal 7900, @order.total_cents
    assert_equal 210, @order.order_items.sole.tax_rate_bps
    assert_equal "locker", @order.delivery_snapshot.dig("selection", "service", "kind")
    assert_equal Delivery::SendcloudConfiguration::LOCKER_OPTION, @order.delivery_snapshot.dig("selection", "service", "service_code")
    body = paid_import
    assert_equal "000042", body.dig("service_point_details", "id")
    assert_equal "Mondial Relay Locker", body.dig("shipping_details", "delivery_indicator")
    assert_equal @order.total_cents, @order.tax_breakdown.sum { |group| group.fetch("total_excl_tax_cents") + group.fetch("tax_cents") }
  end

  test "ordinary mixed and soft baskets no longer need an exact registry entry" do
    [ { "SVL-PAIL-S100" => 2 }, { "SVL-PAIL-P250" => 1, "SVL-SPIRATHLON-110" => 1 } ].each do |contents|
      basket(contents)
      @order = quote_and_create
      assert @order.delivery_snapshot.dig("parcel", "parcel", "weight", "value").to_i.positive?
      assert_equal false, @order.delivery_snapshot.dig("parcel", "preparation", "physical_capacity_validated")
      assert_equal true, @order.delivery_snapshot.dig("parcel", "preparation", "manual_preparation_required")
    end
  end

  test "missing home service expired or unavailable point and changed selection fail without orders" do
    destination("84", mode: "home")
    @home_available = false
    assert_no_difference [ "Order.count", "SolidQueue::Job.count" ] do
      assert_delivery_error(:service_unavailable) { token }
    end
    destination("84")
    selection = token
    travel 11.minutes do
      assert_delivery_error(:stale_selection) { checkout.quote!(request: @request, token: selection) }
    end
    @point["is_expired"] = true
    assert_delivery_error(:service_unavailable) { checkout.quote!(request: @request, token: selection) }
    @point["is_expired"] = false
    @request.mode = "home"
    assert_delivery_error(:stale_selection) { checkout.quote!(request: @request, token: selection) }
    assert_empty @sessions.creates
    assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckoutAccess.public! }
  end

  test "unknown modes invalid addresses and non Mondial Relay options cannot reach another carrier" do
    @request.mode = "express"
    assert_delivery_error(:invalid_address) { token }
    @request.mode = "relay"
    @request.postcode = "invalid"
    assert_delivery_error(:invalid_address) { token }
    configuration = Delivery::SendcloudConfiguration.new(public_key: "test-only", secret_key: "test-only",
      shipping_option_code: "mondial_relay:synthetic", home_shipping_option_code: "other_carrier:home",
      contract_mode: "sendcloud", weight_grams: "620", length_cm: "24", width_cm: "28", height_cm: "5",
      sender_street: "3 rue Fictive", sender_postcode: "84000", sender_city: "Ville de test", parcel_validation_reference: "test-only")
    before = @requests.size
    provider = Delivery::SendcloudRelay.new(configuration: configuration, points: @points, shipping: @shipping)
    assert_delivery_error(:service_unavailable) { provider.verify_home(address: { "country_code" => "FR" }) }
    assert_equal before, @requests.size
  end

  test "Home requires exact carrier mode supported fields weight and dimensions" do
    destination("84", mode: "home")
    [ { "carrier" => { "code" => "other_carrier" } },
      { "requirements" => { "is_service_point_required" => true } },
      { "requirements" => { "fields" => [ "unsupported_field" ] } },
      { "functionalities" => { "last_mile" => "service_point" } },
      { "functionalities" => { "returns" => true } },
      { "max_dimensions" => nil },
      { "max_dimensions" => { "width" => "20" } },
      { "weight" => { "min" => { "value" => "1000", "unit" => "g" } } } ].each do |override|
      @option_overrides = override
      assert_no_difference "Order.count" do
        assert_delivery_error(:service_unavailable) { token }
      end
    end
    @option_overrides = {}
    assert token.present?
  end
end
