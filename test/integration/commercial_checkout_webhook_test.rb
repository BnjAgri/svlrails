require "test_helper"
require "minitest/mock"
require_relative "../support/commercial_checkout_helpers"

class CommercialCheckoutWebhookTest < ActionDispatch::IntegrationTest
  include CommercialCheckoutHelpers
  self.use_transactional_tests = false

  setup do
    setup_commercial_checkout
    @order = quote_and_create(promotion: true)
    checkout.pay!
    @previous_secret = Rails.application.config.x.stripe.webhook_secret
    @webhook_secret = "whsec_synthetic_21oa"
    Rails.application.config.x.stripe.webhook_secret = @webhook_secret
  end

  teardown do
    Rails.application.config.x.stripe.webhook_secret = @previous_secret
    cleanup_commercial_checkout
  end

  test "signed HTTP webhook cannot activate the test-only commercial processing interface" do
    body = paid_event.to_json
    digest = Stripe::Webhook::Signature.compute_signature(Time.current, body, @webhook_secret)
    signature = Stripe::Webhook::Signature.generate_header(Time.current, digest)
    assert_no_difference [ "PromotionCodeRedemption.count", "SolidQueue::Job.count", "StripePaymentIncident.count" ] do
      post stripe_webhook_path(commercial: true, simulation: true, enabled: true), params: body,
        headers: { "CONTENT_TYPE" => "application/json", "HTTP_STRIPE_SIGNATURE" => signature }
      assert_response :unprocessable_content
    end
    assert @order.reload.pending?
    assert @order.promotion_reservation.reload.held?
  end

  test "unsigned commercial HTTP payment is rejected before processing" do
    assert_no_difference [ "PromotionCodeRedemption.count", "SolidQueue::Job.count" ] do
      post stripe_webhook_path, params: paid_event.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      assert_response :bad_request
    end
    assert @order.reload.pending?
  end

  test "signed transport and explicitly injected test handler confirm atomically and retry a queue failure" do
    event = paid_event
    handler = ProcessStripeWebhook.for_test(event)
    # Scoped test injection only: no route, ENV or application setting selects it.
    factory = lambda do |parsed|
      assert_equal event, parsed
      handler
    end
    ProcessStripeWebhook.stub(:new, factory) do
      assert_no_difference [ "PromotionCodeRedemption.count", "SolidQueue::Job.count" ] do
        OrderMailer.stub(:admin_order_paid, ->(*) { broken_delivery }) do
          assert_raises(RuntimeError) { signed_request(event) }
        end
      end
      assert @order.reload.pending?
      assert_nil @order.paid_at
      assert @order.promotion_reservation.reload.held?
      assert_difference "PromotionCodeRedemption.count", 1 do
        assert_difference "SolidQueue::Job.count", 2 do
          signed_request(event)
          assert_response :ok
        end
      end
      assert @order.reload.paid?
      assert @order.paid_at
      assert @order.promotion_reservation.reload.confirmed?
      assert_no_difference [ "PromotionCodeRedemption.count", "SolidQueue::Job.count" ] do
        signed_request(event)
        assert_response :ok
      end
    end
  end

  private

  def signed_request(event)
    body = event.to_json
    now = Time.current
    digest = Stripe::Webhook::Signature.compute_signature(now, body, @webhook_secret)
    signature = Stripe::Webhook::Signature.generate_header(now, digest)
    post stripe_webhook_path, params: body,
      headers: { "CONTENT_TYPE" => "application/json", "HTTP_STRIPE_SIGNATURE" => signature }
  end
end
