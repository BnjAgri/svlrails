require_relative "commercial_checkout_ui"

# Shared synthetic dependencies for HTTP and browser connection tests.
module CommercialCheckoutFlow
  include StripeCheckoutPreparationHelpers

  def setup_checkout_flow
    freeze_time
    @initial_attempts = CheckoutAttempt.pluck(:id)
    @initial_jobs = SolidQueue::Job.pluck(:id)
    @old_adapter = OrderMailDeliveryJob.queue_adapter
    OrderMailDeliveryJob.queue_adapter = :solid_queue
    @product = Product.create!(name: "Pot fictif raccordement", sku: "FLOW-#{SecureRandom.hex(4)}",
      slug: "flow-#{SecureRandom.hex(8)}", price_cents: 3000, active: true)
    @promotion = PromotionCode.create!(code: "FLOW#{SecureRandom.hex(4).upcase}",
      fixed_amount_cents: 1, active: true, max_uses: 1, once_per_customer: true)
    @fixture = CommercialCheckoutUi::Fixture.new(@product)
    @sessions = RecordingSessions.new
    @fixture.client = fake_client(@sessions)
    @sessions.on_create = lambda do |payload, _options|
      attempt = StripeCheckoutAttempt.where(order_id: payload.fetch("client_reference_id")).order(:generation).last
      remote_session(attempt, id: "cs_test_flow_#{attempt.id}")
    end
    @sessions.on_retrieve = lambda do |id, *|
      remote_session(StripeCheckoutAttempt.find_by!(stripe_session_id: id))
    end
    @guest = DeliveryFakes.attributes.merge(email: "invite@example.test", promotion_code: "")
    @previous_secret = Rails.application.config.x.stripe.webhook_secret
    Rails.application.config.x.stripe.webhook_secret = "whsec_synthetic_b4"
  end

  def cleanup_checkout_flow
    CommercialCheckoutUi.fixture = nil
    attempts = CheckoutAttempt.where.not(id: @initial_attempts)
    ids = attempts.pluck(:order_id).compact
    SolidQueue::Job.where.not(id: @initial_jobs).destroy_all
    StripeCheckoutAttempt.where(order_id: ids).order(generation: :desc).each(&:delete)
    StripePaymentIncident.where(order_id: ids).delete_all
    PromotionReservation.where(order_id: ids).delete_all
    PromotionCodeRedemption.where(order_id: ids).delete_all
    attempts.delete_all
    OrderItem.where(order_id: ids).delete_all
    Order.where(id: ids).delete_all
    @promotion.destroy!
    @product.destroy!
    OrderMailDeliveryJob.queue_adapter = @old_adapter
    Rails.application.config.x.stripe.webhook_secret = @previous_secret
  end

  def connected_checkout
    Delivery::HttpJson.stub(:new, ->(*) { flunk "Real delivery HTTP forbidden" }) do
      Stripe::StripeClient.stub(:new, ->(*) { flunk "Real Stripe client forbidden" }) do
        CommercialCheckoutUi.render_with(@fixture) { yield }
      end
    end
  end

  def flow_paid_event(order)
    attempt = order.stripe_checkout_attempts.sole
    checkout = remote_session(attempt, status: "complete", payment_status: "paid",
      payment_intent: "pi_test_flow_#{attempt.id}").to_hash.deep_stringify_keys
    checkout["object"] = "checkout.session"
    { "id" => "evt_flow_#{attempt.id}", "type" => "checkout.session.completed", "livemode" => false,
      "data" => { "object" => checkout } }
  end

  def signed_flow_webhook(event, transport: self)
    payload = event.to_json
    now = Time.current
    digest = Stripe::Webhook::Signature.compute_signature(now, payload, "whsec_synthetic_b4")
    signature = Stripe::Webhook::Signature.generate_header(now, digest)
    handler = ProcessStripeWebhook.for_test(event)
    ProcessStripeWebhook.stub(:new, ->(parsed) { assert_equal(event, parsed); handler }) do
      transport.post stripe_webhook_path, params: payload,
        headers: { "CONTENT_TYPE" => "application/json", "HTTP_STRIPE_SIGNATURE" => signature }
    end
  end
end
