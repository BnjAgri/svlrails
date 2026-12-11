require "test_helper"
require "minitest/mock"
require_relative "../support/commercial_checkout_helpers"

class PaillettesLotCheckoutTest < ActiveSupport::TestCase
  include CommercialCheckoutHelpers
  self.use_transactional_tests = false

  setup do
    setup_commercial_checkout
    @product.update!(sku: "SVL-PAIL-S100", net_weight_grams: 100, shipping_weight_grams: 110)
    set_quantity(10)
  end

  teardown { cleanup_commercial_checkout }

  %w[home relay locker].each do |kind|
    test "loyalty lot preserves the #{kind} selection and sends 66 euros to Stripe" do
      set_quantity(4)
      @relay.kind = kind if kind == "locker"
      @request = Delivery::Request.new(DeliveryFakes.attributes.merge(mode: "home")) if kind == "home"
      assert_equal 6600, SessionCart.new(@browser).subtotal_cents

      @order = quote_and_create
      assert_equal [ 7000, 400, 0, 6600 ], @order.attributes.values_at("subtotal_cents", "discount_cents", "shipping_cents", "total_cents")
      assert_equal [ 4, 1750, 400, 6256, 344 ],
        @order.order_items.sole.attributes.values_at("quantity", "unit_price_cents", "discount_cents", "total_excl_tax_cents", "tax_cents")
      assert_equal @request.mode, @order.delivery_snapshot.fetch("mode")
      assert_equal kind, @order.delivery_snapshot.dig("selection", "service", "kind")
      assert_nil @order.promotion_reservation

      payload = stripe_payload
      assert_equal [ [ 4, 1650 ] ], technical_prices(payload)
      assert_equal 0, payload.dig("shipping_options", 0, "shipping_rate_data", "fixed_amount", "amount")
      assert_equal 6600, stripe_total(payload)
    end
  end

  test "cart persisted order tax and Stripe request agree on the 150 euro lot" do
    assert_equal 15000, SessionCart.new(@browser).subtotal_cents
    @order = quote_and_create
    assert_equal [ 17500, 2500, 0, 15000 ], @order.reload.attributes.values_at("subtotal_cents", "discount_cents", "shipping_cents", "total_cents")
    item = @order.order_items.sole
    assert_equal [ 10, 1750, 2500, 14218, 782 ], item.attributes.values_at("quantity", "unit_price_cents", "discount_cents", "total_excl_tax_cents", "tax_cents")
    assert_nil @order.promotion_snapshot
    assert_nil @order.promotion_reservation
    assert_equal "1250", @order.delivery_snapshot.dig("parcel", "parcel", "weight", "value")
    assert_equal true, @order.delivery_snapshot.dig("parcel", "preparation", "physical_capacity_validated")
    payload = stripe_payload
    assert_equal [ [ 10, 1500 ] ], technical_prices(payload)
    assert_equal 15000, stripe_total(payload)
    # The payment builder continues using frozen amounts after catalogue changes.
    @product.update!(price_cents: 1999, active: false)
    assert_equal payload, stripe_payload
  end

  test "the code is reserved only for its discount after the lot price" do
    @promotion.update!(fixed_amount_cents: nil, discount_percent: "10", minimum_subtotal_cents: 15000)
    @order = quote_and_create(promotion: true)
    assert_equal [ 17500, 4000, 13500 ], @order.attributes.values_at("subtotal_cents", "discount_cents", "total_cents")
    assert_equal 2500, @order.promotion_snapshot.fetch("quantity_discount_cents")
    assert_equal 1500, @order.promotion_reservation.discount_cents
    assert_equal [ 12796, 704 ], @order.order_items.sole.attributes.values_at("total_excl_tax_cents", "tax_cents")
    assert_equal [ [ 10, 1350 ] ], technical_prices(stripe_payload)
    assert_equal 13500, stripe_total(stripe_payload)
    body = Rails.application.config.x.order_email.stub(:from, "boutique@example.test") do
      OrderMailer.order_created(@order).body.decoded
    end
    assert_includes body, "lots et code #{@promotion.code}"
    assert_includes body, "135,00 €"
    # Entire payment lifecycle uses a recording client, with no Stripe request.
    checkout.pay!
    @product.update!(price_cents: 1999)
    @promotion.update!(active: false, discount_percent: "50")
    webhook
    assert @order.reload.paid?
    assert_equal 1500, @promotion.redemptions.sole.discount_cents
    assert_no_difference "PromotionCodeRedemption.count" do
      webhook
    end
  end

  test "fixed code and quantities over ten keep the exact charge including rounding" do
    set_quantity(11)
    @order = quote_and_create(promotion: true)
    assert_equal [ 19250, 2600, 16650 ], @order.attributes.values_at("subtotal_cents", "discount_cents", "total_cents")
    assert_equal 100, @order.promotion_reservation.discount_cents
    assert_equal 16650, stripe_total(stripe_payload)
    assert_equal 11, stripe_payload.fetch("line_items").sum { |line| line.fetch("quantity") }
  end

  test "a changed quantity invalidates an accepted lot quote without a partial order" do
    selection = token
    quote = checkout.quote!(request: @request, token: selection)
    set_quantity(11)
    assert_no_difference [ "Order.count", "OrderItem.count", "PromotionReservation.count" ] do
      assert_raises(CommercialCheckout::Invalid, Delivery::Preparation::Error) do
        checkout.create!(quote_digest: quote.quote_digest, request: @request, token: selection)
      end
    end
  end

  test "a changed catalogue price invalidates a lot quote even when the net lot price stays fixed" do
    selection = token
    quote = checkout.quote!(request: @request, token: selection)
    @product.update!(price_cents: 1800)
    assert_no_difference [ "Order.count", "OrderItem.count", "PromotionReservation.count" ] do
      assert_raises(CommercialCheckout::Invalid) do
        checkout.create!(quote_digest: quote.quote_digest, request: @request, token: selection)
      end
    end
  end

  private

  def set_quantity(quantity)
    @browser[:cart] = { @product.id.to_s => quantity }
    # Real packaging selection; only sender and carrier responses are synthetic.
    configuration = Delivery::SendcloudConfiguration.new(
      shipping_option_code: Delivery::SendcloudConfiguration::RELAY_OPTION, contract_mode: "sendcloud",
      sender_street: "1 rue Fictive", sender_postcode: "84000", sender_city: "Ville de test")
    @parcels = Delivery::CartParcelProfiles.new(configuration: configuration)
    profile = @parcels.for_lines!([ { "sku" => @product.sku, "quantity" => quantity,
      "net_weight_grams" => 100, "shipping_weight_grams" => 110 } ])
    @relay.overrides["contract_reference"] = profile.configuration.profile_reference
    @home.overrides["contract_reference"] = profile.configuration.profile_reference
  end

  def stripe_payload
    StripeCheckoutRequest.build(order: @order.reload, generation: 1, settings: stripe_settings).fetch(:request_payload)
  end

  def technical_prices(payload)
    payload.fetch("line_items").map { |line| [ line.fetch("quantity"), line.dig("price_data", "unit_amount") ] }
  end

  def stripe_total(payload)
    payload.fetch("line_items").sum { |line| line.fetch("quantity") * line.dig("price_data", "unit_amount") } +
      payload.dig("shipping_options", 0, "shipping_rate_data", "fixed_amount", "amount")
  end
end
