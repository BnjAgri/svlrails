require "test_helper"
require "timeout"
require_relative "../support/stripe_stub"

class StripeCancellationConcurrencyTest < ActiveSupport::TestCase
  include StripeStub
  include ActionMailer::TestHelper
  self.use_transactional_tests = false

  setup do
    @order = Order.create!(customer_email: "concurrency@example.test", shipping_first_name: "Test", shipping_last_name: "Customer",
      shipping_address: "Test address", shipping_postcode: "75001", shipping_city: "Paris",
      stripe_checkout_session_id: "cs_concurrent", subtotal_cents: 2400, total_cents: 2400)
    @old_secret = Rails.application.config.x.stripe.secret_key
    Rails.application.config.x.stripe.secret_key = "sk_test_stub"
  end

  teardown do
    Rails.application.config.x.stripe.secret_key = @old_secret
    if @order
      StripePaymentIncident.where(order_id: @order.id).delete_all
      @order.destroy!
    end
  end

  test "cancellation network calls have no SQL transaction and hold the shared Stripe lock" do
    blocked_cancellation do |worker|
      assert_raises(StripeOrderLock::Busy) do
        StripeOrderLock.synchronize(Order.find(@order.id)) { flunk "The cancellation must retain its lock" }
      end
      finish(worker)
      assert_equal true, worker.value
    end
    assert @order.reload.cancelled?
    assert_enqueued_emails 1
  end

  test "concurrent cancellation requests do not duplicate transitions or mail" do
    blocked_cancellation do |worker|
      assert_raises(OrderWorkflow::InvalidTransition) { OrderWorkflow.new(Order.find(@order.id)).cancel! }
      finish(worker)
      assert_equal true, worker.value
    end
    assert @order.reload.cancelled?
    assert_enqueued_emails 1
  end

  test "webhook during remote expiry wins the final state check without a false cancellation email" do
    blocked_cancellation do |worker|
      ProcessStripeWebhook.new(paid_event).call
      finish(worker)
      assert_kind_of OrderWorkflow::InvalidTransition, worker.value
    end
    assert @order.reload.paid?
    assert_enqueued_emails 2
    assert_enqueued_email_with OrderMailer, :order_paid, args: [ @order ]
    assert_enqueued_email_with OrderMailer, :admin_order_paid, args: [ @order ]
  end

  test "concurrent late webhook retries persist one incident and one administrative notification" do
    @order.update!(status: :cancelled)
    workers = 2.times.map do
      Thread.new do
        Order.connection_pool.with_connection { ProcessStripeWebhook.new(paid_event).call }
      end
    end
    workers.each { |worker| Timeout.timeout(5) { worker.value } }
    assert_equal 1, @order.stripe_payment_incidents.count
    assert @order.reload.cancelled?
    assert_enqueued_emails 1
  end

  private

  def paid_event
    { "id" => "evt_concurrent", "type" => "checkout.session.completed", "data" => { "object" => {
      "object" => "checkout.session", "id" => "cs_concurrent", "mode" => "payment", "payment_status" => "paid",
      "amount_total" => 2400, "currency" => "eur", "metadata" => { "order_id" => @order.id.to_s }, "payment_intent" => "pi_concurrent"
    } } }
  end

  def blocked_cancellation
    entered = Queue.new
    @release = Queue.new
    release = @release
    reads = 0
    sessions = Object.new
    sessions.define_singleton_method(:retrieve) do |_|
      reads += 1
      if reads == 1
        entered << Order.connection_pool.with_connection(&:transaction_open?)
        release.pop
      end
      Stripe::StripeObject.construct_from(id: "cs_concurrent", status: reads == 1 ? "open" : "expired",
        payment_status: "unpaid", payment_intent: nil)
    end
    sessions.define_singleton_method(:expire) { |_| nil }
    with_stripe_sessions(sessions) do
      worker = Thread.new do
        Order.connection_pool.with_connection { OrderWorkflow.new(Order.find(@order.id)).cancel! }
      rescue StandardError => error
        error
      end
      begin
        assert_equal false, Timeout.timeout(5) { entered.pop }, "Stripe network call must run outside a SQL transaction"
        yield worker
      ensure
        release << true
        worker.join(5)
      end
    end
  end

  def finish(worker)
    @release << true
    assert worker.join(5), "Cancellation worker must finish"
  end
end
