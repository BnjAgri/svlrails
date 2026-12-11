module StripeCheckoutPreparationHelpers
  class RecordingSessions
    attr_accessor :on_create, :on_retrieve
    attr_reader :creates, :reads, :transactions

    def initialize
      @creates = []
      @reads = []
      @transactions = []
    end

    def create(payload, options)
      @transactions << Order.connection.transaction_open?
      @creates << [ payload.deep_dup, options.deep_dup ]
      on_create.call(payload, options)
    end

    def retrieve(id, params, options)
      @transactions << Order.connection.transaction_open?
      @reads << [ id, params, options ]
      on_retrieve.call(id, params, options)
    end
  end

  def stripe_settings(**overrides)
    StripeCheckoutRequest::Settings.new(**{
      success_url: "https://shop.example.test/orders/success?session_id={CHECKOUT_SESSION_ID}",
      cancel_url: "https://shop.example.test/orders/cancel", minimum_cents: 50,
      api_version: "2026-08-26.dahlia", livemode: false, verified: true, reference: "synthetic-test-config"
    }.merge(overrides))
  end

  def commercial_order(quantity: 2, price: 3950, promotion: nil, mode: "relay", policy: CommercialPolicy.load)
    @products ||= []
    @orders ||= []
    product = Product.create!(name: "Pot historique", sku: "TEST-#{SecureRandom.hex(4)}",
      slug: "stripe-preparation-#{SecureRandom.hex(8)}", price_cents: price)
    @products << product
    rule = { rate_bps: 550, reference: "synthetic", validation_state: "pending_validation" }
    quote = CalculateCommercialCheckout.new(
      lines: [ { product_id: product.id, sku: product.sku, name: product.name,
        unit_price_cents: price, quantity: quantity } ], policy: policy,
      delivery: { mode: mode, country_code: "FR", department_code: "84", relay_reference: mode == "relay" ? "000042" : nil },
      fiscal: { version: "test-only", reference: "test-only", validation_state: "pending_validation",
        products: { product.sku => rule }, shipping: rule.merge(classification: "test") },
      payment_minimum_cents: 50, at: Time.current, customer_email: "stripe@example.test", promotion: promotion).call
    order = Order.create!({ customer_email: "stripe@example.test", shipping_first_name: "Test", shipping_last_name: "Customer",
      shipping_address: "Test address", shipping_postcode: "84000", shipping_city: "Avignon" }.merge(quote.order_attributes))
    @orders << order
    order.order_items.create!(quote.item_attributes.sole)
    order
  end

  def fixed_promotion(cents)
    { active: true, snapshot: { "code" => "TEST", "currency" => "EUR", "discount_percent" => nil,
      "fixed_amount_cents" => cents, "minimum_subtotal_cents" => nil, "max_uses" => nil,
      "once_per_customer" => false, "starts_at" => nil, "ends_at" => nil } }
  end

  def percent_promotion(value)
    fixed_promotion(1).deep_merge(snapshot: { "fixed_amount_cents" => nil, "discount_percent" => value })
  end

  def stripe_service(order = @order, client: @client, settings: stripe_settings)
    PrepareStripeCheckoutSession.new(order: order, settings: settings, client: client)
  end

  def fake_client(sessions, intents: nil)
    Struct.new(:v1).new(Struct.new(:checkout, :payment_intents).new(Struct.new(:sessions).new(sessions), intents))
  end

  def remote_session(attempt = @order.stripe_checkout_attempts.order(:generation).last, **overrides)
    Stripe::StripeObject.construct_from({
      id: attempt.stripe_session_id || "cs_generation_#{attempt.generation}_#{attempt.order_id}",
      mode: "payment", currency: "eur", amount_total: attempt.total_cents,
      client_reference_id: attempt.order_id.to_s, metadata: attempt.request_payload.fetch("metadata"),
      livemode: false, status: "open", payment_status: "unpaid", payment_intent: nil,
      url: "https://checkout.stripe.com/c/pay/test"
    }.merge(overrides))
  end

  def assert_stripe_invalid(code, &block)
    error = assert_raises(StripeCheckoutRequest::Invalid, &block)
    assert_equal code, error.code
  end

  def clean_stripe_preparation_data
    ids = @orders.to_a.map(&:id)
    StripeCheckoutAttempt.where(order_id: ids).order(generation: :desc).each(&:delete)
    @orders.to_a.each(&:destroy!)
    @products.to_a.each(&:destroy!)
  end
end
