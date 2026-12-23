require "test_helper"
require_relative "../support/stripe_checkout_preparation_helpers"

class StripeCheckoutRequestTest < ActiveSupport::TestCase
  include StripeCheckoutPreparationHelpers

  test "Duo quantity two keeps historical name and free shipping with exact totals" do
    order = commercial_order
    request = build(order)
    payload = request.fetch(:request_payload)
    assert_equal [ [ 2, 3950 ] ], technical_prices(payload)
    assert_equal "fr", payload.fetch("locale")
    assert_equal "Pot historique", payload.dig("line_items", 0, "price_data", "product_data", "name")
    assert_equal "Livraison en relais", payload.dig("shipping_options", 0, "shipping_rate_data", "display_name")
    assert_equal 0, shipping(payload)
    assert_equal 7900, request.fetch(:total_cents)
    assert_equal 1, order.order_items.count
    assert payload.frozen?
    assert payload.fetch("line_items").frozen?
    assert_equal StripeCheckoutRequest.digest(payload), request.fetch(:request_digest)
    assert_equal payload.fetch("metadata"), payload.dig("payment_intent_data", "metadata")
    assert_equal false, payload.fetch("allow_promotion_codes")
    assert_equal({ "enabled" => false }, payload.fetch("automatic_tax"))
    assert_equal({ "enabled" => false }, payload.fetch("adaptive_pricing"))
    assert_equal({ "recovery" => { "enabled" => false } }, payload.fetch("after_expiration"))
  end

  test "fixed discount nondivisible by quantity splits deterministically and preserves local tax line" do
    order = commercial_order(quantity: 3, price: 1750, promotion: fixed_promotion(1))
    before = order.order_items.sole.attributes
    payload = build(order).fetch(:request_payload)
    assert_equal [ [ 1, 1749 ], [ 2, 1750 ] ], technical_prices(payload)
    assert_equal 350, shipping(payload)
    assert_equal 5599, order.total_cents
    assert_equal before, order.order_items.sole.attributes
    assert_equal 1, order.order_items.count
    assert_equal 1, payload.fetch("line_items").map { |line| line.dig("price_data", "product_data", "metadata", "order_item_id") }.uniq.size
  end

  test "frozen requests from before the receipt remain valid without changing their retry payload" do
    order = commercial_order
    request = build(order)
    payload = request.fetch(:request_payload).except("custom_text")
    attempt = StripeCheckoutAttempt.new(request.merge(order: order, generation: 1,
      request_payload: payload, request_digest: StripeCheckoutRequest.digest(payload)))
    assert StripeCheckoutRequest.verify!(attempt, order)
    assert_not StripeCheckoutRequest.successor(attempt).fetch(:request_payload).key?("custom_text")
  end

  test "proportional discount and home shipping match each frozen cent" do
    order = commercial_order(promotion: percent_promotion("12.5"), mode: "home")
    payload = build(order).fetch(:request_payload)
    assert_equal 988, order.discount_cents
    assert_equal [ [ 2, 3456 ] ], technical_prices(payload)
    assert_equal 590, shipping(payload)
    assert_equal 7502, order.total_cents
    assert_equal "Livraison à domicile", payload.dig("shipping_options", 0, "shipping_rate_data", "display_name")
  end

  test "100 percent product discount preserves zero unit prices when shipping is payable" do
    order = commercial_order(promotion: percent_promotion("100"))
    payload = build(order).fetch(:request_payload)
    assert_equal [ [ 2, 0 ] ], technical_prices(payload)
    assert_equal 350, shipping(payload)
    assert_equal 350, order.total_cents
  end

  test "changed catalogue prices names and disabled products are never queried by builder" do
    order = commercial_order
    @products.sole.update!(name: "Changed", price_cents: 9999, active: false)
    statements = []
    subscriber = ->(_name, _start, _finish, _id, event) { statements << event[:sql] }
    request = ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") { build(order.reload) }
    assert_equal "Pot historique", request.dig(:request_payload, "line_items", 0, "price_data", "product_data", "name")
    assert_equal [ [ 2, 3950 ] ], technical_prices(request.fetch(:request_payload))
    assert_not statements.any? { |sql| sql.match?(/FROM\s+"(?:products|promotion_codes)"/i) }
  end

  test "mismatched lines and totals are rejected even when each record is individually valid" do
    order = commercial_order
    order.order_items.sole.delete
    assert_stripe_invalid(:invalid_contract) { build(order) }
    order = commercial_order
    # Test-only SQL keeps this line internally valid while breaking the Order sum.
    OrderItem.where(order_id: order.id).update_all(unit_price_cents: 1, total_excl_tax_cents: 2, tax_cents: 0)
    assert_stripe_invalid(:invalid_contract) { build(order) }
  end

  test "legacy contract missing historic name and unsupported delivery are rejected" do
    assert_stripe_invalid(:legacy_contract) { build(orders(:guest)) }
    order = commercial_order
    OrderItem.where(order_id: order.id).update_all(product_name: nil)
    assert_stripe_invalid(:invalid_line_snapshot) { build(order.reload) }
    order = commercial_order
    snapshot = order.delivery_snapshot.merge("mode" => "unknown")
    Order.where(id: order.id).update_all(delivery_snapshot: snapshot)
    assert_stripe_invalid(:invalid_delivery) { build(order.reload) }
  end

  test "zero and below applicable minimum fail without artificial adjustment" do
    configuration = CommercialPolicy.load.configuration.deep_dup
    configuration.fetch("delivery").fetch("relay")["customer_price_cents"] = 0
    policy = CommercialPolicy.new(configuration)
    zero = commercial_order(price: 0, policy: policy)
    assert_stripe_invalid(:zero_total) { build(zero) }
    small = commercial_order(price: 1, quantity: 1, policy: policy)
    assert_stripe_invalid(:below_minimum) { build(small) }
  end

  test "configuration must provide verified URLs version mode and positive integer minimum" do
    [ { verified: false }, { reference: "" }, { minimum_cents: nil }, { minimum_cents: 0 },
      { minimum_cents: 50.0 }, { api_version: "" }, { livemode: nil } ].each do |override|
      assert_stripe_invalid(:unverified_configuration) { stripe_settings(**override) }
    end
    [ "http://shop.example.test", "https://user:pass@shop.example.test", "/relative", "https://shop.example.test/#fragment", nil ].each do |url|
      assert_stripe_invalid(:invalid_return_url) { stripe_settings(success_url: url) }
    end
  end

  private

  def build(order)
    StripeCheckoutRequest.build(order: order, generation: 1, settings: stripe_settings)
  end

  def technical_prices(payload)
    payload.fetch("line_items").map { |line| [ line.fetch("quantity"), line.dig("price_data", "unit_amount") ] }
  end

  def shipping(payload)
    payload.dig("shipping_options", 0, "shipping_rate_data", "fixed_amount", "amount")
  end
end
