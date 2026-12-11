module PromotionReservationHelpers
  def reservation_order(promotion: @promotion, email: "guest@example.test")
    rule = { rate_bps: 550, reference: "test-only", validation_state: "pending_validation" }
    quote = CalculateCommercialCheckout.new(
      lines: [ { product_id: 1, sku: "TEST", name: "Test", unit_price_cents: 1750, quantity: 2 } ],
      policy: CommercialPolicy.load, delivery: { mode: "relay", country_code: "FR", department_code: "84" },
      fiscal: { version: "test", reference: "test-only", validation_state: "pending_validation",
        products: { "TEST" => rule }, shipping: rule.merge(classification: "test") },
      payment_minimum_cents: 50, customer_email: email, at: Time.current,
      promotion: { active: true, snapshot: promotion.commercial_snapshot, confirmed_uses: 0, customer_already_used: false }).call
    Order.create!({ customer_email: email, shipping_first_name: "Test", shipping_last_name: "Customer",
      shipping_address: "Test address", shipping_postcode: "84000", shipping_city: "Avignon" }.merge(quote.order_attributes))
  end

  def reserve(order = @order, promotion = @promotion, **options)
    @service.reserve!(order_id: order.id, promotion_code_id: promotion.id, **options)
  end

  def assert_invalid(code, &block)
    error = assert_raises(PromotionReservations::Invalid, &block)
    assert_equal code, error.code
  end

  def no_checkout_proof
    { "source" => "no_checkout", "checked_at" => Time.current.iso8601(6),
      "checkout_session_id" => nil, "payment_intent_id" => nil }
  end

  def expired_checkout_proof
    { "source" => "stripe", "checked_at" => Time.current.iso8601(6), "checkout_session_id" => "cs_test",
      "checkout_status" => "expired", "payment_status" => "unpaid", "payment_intent_id" => nil }
  end

  def record_test_payment(order = @order)
    order.update!(status: :paid, paid_at: Time.current)
    @service.confirm!(order_id: order.id)
  end
end
