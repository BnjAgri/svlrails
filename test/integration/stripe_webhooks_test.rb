require "test_helper"

class StripeWebhooksTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper
  setup do
    @order = orders(:guest)
    @order.update!(stripe_checkout_session_id: "cs_test_order", subtotal_cents: 2400, total_cents: 2400)
    @secret = "whsec_test_only"
    @previous_secret = Rails.application.config.x.stripe.webhook_secret
    Rails.application.config.x.stripe.webhook_secret = @secret
    @event = {
      id: "evt_test", object: "event", type: "checkout.session.completed",
      data: { object: {
        id: "cs_test_order", object: "checkout.session", mode: "payment",
        payment_status: "paid", currency: "eur", amount_total: 2400,
        metadata: { order_id: @order.id.to_s }, payment_intent: "pi_test_order"
      } }
    }
  end

  teardown do
    Rails.application.config.x.stripe.webhook_secret = @previous_secret
  end

  test "verified completion marks the order paid and stores the payment intent" do
    freeze_time do
      assert_enqueued_emails(2) { deliver }
      assert_enqueued_email_with OrderMailer, :order_paid, args: [ @order ]
      assert_enqueued_email_with OrderMailer, :admin_order_paid, args: [ @order ]
      assert_response :ok
      assert @order.reload.paid?
      assert_equal Time.current, @order.paid_at
      assert_equal "pi_test_order", @order.stripe_payment_intent_id
    end
  end

  test "retry and a second event for the session do not repeat the transition" do
    deliver
    assert_response :ok
    original = @order.reload.attributes
    travel 1.hour do
      assert_no_enqueued_emails { deliver }
      assert_response :ok
      @event[:id] = "evt_another"
      assert_no_enqueued_emails { deliver }
      assert_response :ok
    end
    assert_equal original, @order.reload.attributes
  end

  test "invalid signature missing signature and expired signature are rejected" do
    body = @event.to_json
    [ "invalid", nil, signature(body, timestamp: 10.minutes.ago),
      signature(body, secret: "whsec_wrong") ].each do |header|
      post stripe_webhook_path, params: body, headers: headers(header)
      assert_response :bad_request
      assert_unpaid
    end
  end

  test "tampering with a signed body is rejected" do
    body = @event.to_json
    post stripe_webhook_path, params: body + " ", headers: headers(signature(body))
    assert_response :bad_request
    assert_unpaid
  end

  test "unknown event is acknowledged without payment changes" do
    @event[:type] = "customer.created"
    @event[:data] = nil
    deliver
    assert_response :ok
    assert_unpaid
  end

  test "unpaid completion waits for asynchronous payment success" do
    session_data[:payment_status] = "unpaid"
    deliver
    assert_response :ok
    assert_unpaid
    @event[:type] = "checkout.session.async_payment_succeeded"
    session_data[:payment_status] = "paid"
    deliver
    assert_response :ok
    assert @order.reload.paid?
  end

  test "payment intent is optional and expanded intents are supported" do
    session_data.delete(:payment_intent)
    deliver
    assert_response :ok
    assert @order.reload.paid?
    assert_nil @order.stripe_payment_intent_id
    @order.update!(status: :pending, paid_at: nil)
    session_data[:payment_intent] = { id: "pi_expanded", object: "payment_intent" }
    deliver
    assert_response :ok
    assert_equal "pi_expanded", @order.reload.stripe_payment_intent_id
  end

  test "signed invalid JSON and malformed event structures are rejected" do
    [ "{", "null", "[]", "{}", { type: @event[:type], data: [] }.to_json ].each do |body|
      deliver(body: body)
      assert_includes [ 400, 422 ], response.status
      assert_unpaid
    end
  end

  test "invalid metadata and session mismatches cannot mark an order paid" do
    invalid_values = {
      metadata: [ nil, {}, { order_id: "#{@order.id}junk" }, { order_id: [ @order.id ] } ],
      id: [ nil, "cs_other" ], currency: [ "usd" ], amount_total: [ 1, "2400" ],
      mode: [ "subscription" ], payment_intent: [ [] ]
    }
    invalid_values.each do |key, values|
      original = session_data[key]
      values.each do |value|
        session_data[key] = value
        deliver
        assert_response :unprocessable_content
        assert_unpaid
      end
      session_data[key] = original
    end
  end

  test "missing order returns an error so the delivery is not silently lost" do
    session_data[:metadata][:order_id] = (Order.maximum(:id) + 1).to_s
    deliver
    assert_response :not_found
    assert_unpaid
  end

  test "fulfilled and cancelled orders are not transitioned" do
    %i[sent done cancelled].each do |status|
      @order.update!(status: status)
      original = @order.reload.attributes
      deliver
      assert_response :ok
      assert_equal original, @order.reload.attributes
    end
  end

  test "missing signing secret fails closed" do
    Rails.application.config.x.stripe.webhook_secret = nil
    deliver
    assert_response :service_unavailable
    assert_unpaid
  end

  test "paid webhook on cancelled order is recorded and alerts only the administrator" do
    @order.update!(status: :cancelled)
    assert_difference "StripePaymentIncident.count", 1 do
      assert_enqueued_emails 1 do
        deliver
      end
    end
    assert_response :ok
    incident = @order.stripe_payment_incidents.sole
    assert_equal "evt_test", incident.stripe_event_id
    assert_equal "cs_test_order", incident.checkout_session_id
    assert_equal "pi_test_order", incident.payment_intent_id
    assert_equal 2400, incident.amount_cents
    assert_equal "eur", incident.currency
    assert_enqueued_email_with OrderMailer, :payment_review_required, args: [ incident ]
    assert @order.reload.cancelled?
    assert_nil @order.paid_at
    assert @order.payment_review_required?
  end

  test "repeated paid events retain a trail without duplicate alerts or customer messages" do
    @order.update!(status: :cancelled)
    deliver
    assert_response :ok
    assert_no_difference "StripePaymentIncident.count" do
      assert_no_enqueued_emails { deliver }
    end
    @event[:id] = "evt_later"
    @event[:type] = "checkout.session.async_payment_succeeded"
    assert_difference "StripePaymentIncident.count", 1 do
      assert_no_enqueued_emails { deliver }
    end
    assert_response :ok
    assert @order.reload.cancelled?
    assert_equal %w[evt_test evt_later], @order.stripe_payment_incidents.order(:id).pluck(:stripe_event_id)
  end

  test "cancelled order incidents still require signature amount currency session and event identity" do
    @order.update!(status: :cancelled)
    assert_no_difference "StripePaymentIncident.count" do
      body = @event.to_json
      post stripe_webhook_path, params: body, headers: headers("invalid")
      assert_response :bad_request
      [ [ :amount_total, 1 ], [ :currency, "usd" ], [ :id, "cs_wrong" ] ].each do |key, value|
        original = session_data[key]
        session_data[key] = value
        deliver
        assert_response :unprocessable_content
        session_data[key] = original
      end
      @event.delete(:id)
      deliver
      assert_response :unprocessable_content
    end
    assert @order.reload.cancelled?
  end

  test "unsigned query parameters cannot replace signed session metadata" do
    session_data[:metadata] = {}
    deliver(path: stripe_webhook_path(order_id: @order.id, status: "paid"))
    assert_response :unprocessable_content
    assert_unpaid
  end

  private

  def session_data
    @event[:data][:object]
  end

  def deliver(body: @event.to_json, path: stripe_webhook_path)
    post path, params: body, headers: headers(signature(body))
  end

  def signature(body, timestamp: Time.current, secret: @secret)
    digest = Stripe::Webhook::Signature.compute_signature(timestamp, body, secret)
    Stripe::Webhook::Signature.generate_header(timestamp, digest)
  end

  def headers(signature)
    { "CONTENT_TYPE" => "application/json", "HTTP_STRIPE_SIGNATURE" => signature }
  end

  def assert_unpaid
    assert @order.reload.pending?
    assert_nil @order.paid_at
    assert_nil @order.stripe_payment_intent_id
  end
end
