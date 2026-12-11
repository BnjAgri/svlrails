require "test_helper"
require "minitest/mock"

class StripeWebhookDiagnosticsTest < ActionDispatch::IntegrationTest
  self.use_transactional_tests = false

  setup do
    @previous_secret = Rails.application.config.x.stripe.webhook_secret
    Rails.application.config.x.stripe.webhook_secret = "whsec_synthetic_21ob1"
    @previous_adapter = OrderMailDeliveryJob.queue_adapter
    OrderMailDeliveryJob.queue_adapter = :solid_queue
    @original_job_ids = SolidQueue::Job.pluck(:id)
    @order = Order.create!(customer_email: "diagnostic@example.test", shipping_first_name: "Test",
      shipping_last_name: "Diagnostic", shipping_address: "1 rue Fictive", shipping_postcode: "84000",
      shipping_city: "Ville de test", subtotal_cents: 2400, total_cents: 2400)
    @order.update!(stripe_checkout_session_id: "cs_test_diagnostic_#{@order.id}")
  end

  teardown do
    SolidQueue::Job.where.not(id: @original_job_ids).destroy_all
    StripePaymentIncident.where(order_id: @order.id).delete_all
    @order.destroy!
    OrderMailDeliveryJob.queue_adapter = @previous_adapter
    Rails.application.config.x.stripe.webhook_secret = @previous_secret
  end

  test "CLI demonstration is rejected for its missing order ID before any order lookup" do
    event = cli_event
    original = @order.attributes
    Order.stub(:find, ->(*) { flunk "CLI demonstration must fail before order lookup" }) do
      error = assert_raises(ProcessStripeWebhook::InvalidEvent) { ProcessStripeWebhook.new(event).call }
      assert_equal "Missing or invalid order ID", error.message
      assert_no_financial_writes do
        2.times do
          deliver(event)
          assert_response :unprocessable_content
        end
      end
    end
    assert_equal original, @order.reload.attributes
  end

  test "adding a local order ID alone does not authorize the CLI session or its USD amount" do
    event = cli_event
    event.fetch("data").fetch("object")["metadata"] = { "order_id" => @order.id.to_s }
    assert_no_financial_writes do
      deliver(event)
      assert_response :unprocessable_content
    end
    assert @order.reload.pending?
  end

  test "an unsupported event type can be acknowledged without acknowledging an unknown payment" do
    event = cli_event.merge("type" => "product.created", "data" => nil)
    assert_no_financial_writes do
      deliver(event)
      assert_response :ok
    end
    assert @order.reload.pending?
  end

  test "invalid signature on the CLI shape is rejected before business processing" do
    ProcessStripeWebhook.stub(:new, ->(*) { flunk "Invalid signature reached business processing" }) do
      assert_no_financial_writes do
        deliver(cli_event, signature: "invalid")
        assert_response :bad_request
      end
    end
  end

  test "an explicit unknown local order returns 404 and is not recorded as processed" do
    event = matching_event
    event.fetch("data").fetch("object")["metadata"] = { "order_id" => (Order.maximum(:id) + 1).to_s }
    assert_no_financial_writes do
      2.times do
        deliver(event)
        assert_response :not_found
      end
    end
    assert @order.reload.pending?
  end

  test "the observed API snapshot version works with a matching local contract and idempotent replays" do
    event = matching_event
    assert_equal "2026-09-30.endive", event.fetch("api_version")
    assert_same Order.connection_pool, SolidQueue::Job.connection_pool
    freeze_time do
      assert_difference "SolidQueue::Job.count", 2 do
        deliver(event)
        assert_response :ok
      end
      assert @order.reload.paid?
      assert_equal Time.current, @order.paid_at
      assert_equal "pi_cli_diagnostic_synthetic", @order.stripe_payment_intent_id
      original = @order.attributes
      assert_no_financial_writes do
        deliver(event)
        assert_response :ok
        event["id"] = "evt_same_payment_another_event"
        event["type"] = "checkout.session.async_payment_succeeded"
        deliver(event)
        assert_response :ok
      end
      assert_equal original, @order.reload.attributes
    end
  end

  test "a webhook before local session persistence remains retryable after the association is saved" do
    event = matching_event
    session_id = @order.stripe_checkout_session_id
    @order.update!(stripe_checkout_session_id: nil)
    assert_no_financial_writes do
      deliver(event)
      assert_response :unprocessable_content
    end
    assert @order.reload.pending?
    assert_nil @order.paid_at
    @order.update!(stripe_checkout_session_id: session_id)
    assert_difference "SolidQueue::Job.count", 2 do
      deliver(event)
      assert_response :ok
    end
    assert @order.reload.paid?
  end

  test "queue failure returns HTTP 500 rolls back paid and the first job and permits the same event retry" do
    event = matching_event
    assert_no_financial_writes do
      OrderMailer.stub(:admin_order_paid, ->(*) { failed_delivery }) do
        deliver(event)
        assert_response :internal_server_error
      end
    end
    assert @order.reload.pending?
    assert_nil @order.paid_at
    assert_nil @order.stripe_payment_intent_id
    assert_difference "SolidQueue::Job.count", 2 do
      deliver(event)
      assert_response :ok
    end
    assert @order.reload.paid?
    assert_no_financial_writes do
      deliver(event)
      assert_response :ok
    end
  end

  test "incident database failure returns HTTP 500 and never loses a late payment on retry" do
    event = matching_event
    @order.update!(status: :cancelled)
    assert_no_financial_writes do
      StripePaymentIncident.stub(:new, ->(*) { raise ActiveRecord::StatementInvalid, "Synthetic incident persistence failure" }) do
        deliver(event)
        assert_response :internal_server_error
      end
    end
    assert @order.reload.cancelled?
    assert_difference [ "StripePaymentIncident.count", "SolidQueue::Job.count" ], 1 do
      deliver(event)
      assert_response :ok
    end
    assert @order.reload.cancelled?
    assert_nil @order.paid_at
    assert @order.payment_review_required?
    assert_no_financial_writes do
      deliver(event)
      assert_response :ok
    end
  end

  test "late payment alert failure returns HTTP 500 and rolls back its incident before retry" do
    event = matching_event
    @order.update!(status: :cancelled)
    assert_no_financial_writes do
      OrderMailer.stub(:payment_review_required, ->(*) { failed_delivery }) do
        deliver(event)
        assert_response :internal_server_error
      end
    end
    assert @order.reload.cancelled?
    assert_difference [ "StripePaymentIncident.count", "SolidQueue::Job.count" ], 1 do
      deliver(event)
      assert_response :ok
    end
    assert @order.reload.cancelled?
  end

  private

  def cli_event
    # Minimal projection of the observed shape; IDs are invented, no account or
    # customer data is copied. This fixture never calls `stripe trigger`.
    JSON.parse(file_fixture("stripe_cli_checkout_completed.json").read)
  end

  def matching_event
    cli_event.tap do |event|
      event.fetch("data").fetch("object").merge!(
        "id" => @order.stripe_checkout_session_id, "currency" => "eur", "amount_total" => @order.total_cents,
        "client_reference_id" => @order.id.to_s, "metadata" => { "order_id" => @order.id.to_s })
    end
  end

  def deliver(event, signature: nil)
    # Rails::Engine merges env_config over request env. Scope error rendering to
    # this test request so unhandled failures exercise the actual HTTP 500 path.
    previous_exceptions = Rails.application.env_config["action_dispatch.show_exceptions"]
    Rails.application.env_config["action_dispatch.show_exceptions"] = :all
    body = JSON.generate(event)
    now = Time.current
    digest = Stripe::Webhook::Signature.compute_signature(now, body, Rails.application.config.x.stripe.webhook_secret)
    signature ||= Stripe::Webhook::Signature.generate_header(now, digest)
    Stripe::StripeClient.stub(:new, ->(*) { flunk "No Stripe client may be created during webhook diagnostics" }) do
      post stripe_webhook_path, params: body,
        headers: { "CONTENT_TYPE" => "application/json", "HTTP_STRIPE_SIGNATURE" => signature }
    end
  ensure
    Rails.application.env_config["action_dispatch.show_exceptions"] = previous_exceptions
  end

  def assert_no_financial_writes(&block)
    assert_no_difference [ "Order.count", "StripePaymentIncident.count", "SolidQueue::Job.count",
      "PromotionReservation.count", "PromotionCodeRedemption.count", "StripeCheckoutAttempt.count" ], &block
  end

  def failed_delivery
    Object.new.tap do |delivery|
      def delivery.deliver_later
        raise "Synthetic notification queue failure"
      end
    end
  end
end
