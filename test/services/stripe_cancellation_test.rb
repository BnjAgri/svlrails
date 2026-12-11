require "test_helper"
require_relative "../support/stripe_stub"

class StripeCancellationTest < ActiveSupport::TestCase
  include StripeStub
  include ActionMailer::TestHelper

  setup do
    @order = orders(:guest)
    @order.update!(stripe_checkout_session_id: "cs_test_order", subtotal_cents: 2400, total_cents: 2400)
    @old_secret = Rails.application.config.x.stripe.secret_key
    Rails.application.config.x.stripe.secret_key = "sk_test_stub"
  end

  teardown do
    Rails.application.config.x.stripe.secret_key = @old_secret
  end

  test "no session can be cancelled without Stripe configuration and repeats have no effects" do
    @order.update!(stripe_checkout_session_id: nil)
    Rails.application.config.x.stripe.secret_key = nil
    assert_enqueued_email_with OrderMailer, :order_cancelled, args: [ @order ] do
      assert workflow.cancel!
    end
    assert @order.reload.cancelled?
    assert_no_enqueued_emails { assert_not workflow.cancel! }
  end

  test "open session is expired and freshly verified before cancelling" do
    sessions = Minitest::Mock.new
    sessions.expect(:retrieve, stripe_session, [ "cs_test_order" ])
    sessions.expect(:expire, stripe_session(status: "expired"), [ "cs_test_order" ])
    sessions.expect(:retrieve, stripe_session(status: "expired"), [ "cs_test_order" ])
    with_stripe_sessions(sessions) do
      assert_enqueued_email_with OrderMailer, :order_cancelled, args: [ @order ] do
        assert workflow.cancel!
      end
      assert_no_enqueued_emails { assert_not workflow.cancel! }
    end
    sessions.verify
    assert @order.reload.cancelled?
    assert_equal "cs_test_order", @order.stripe_checkout_session_id
  end

  test "expired unpaid session needs no expire request" do
    sessions = Minitest::Mock.new
    sessions.expect(:retrieve, stripe_session(status: "expired"), [ "cs_test_order" ])
    with_stripe_sessions(sessions) { assert workflow.cancel! }
    sessions.verify
    assert @order.reload.cancelled?
  end

  test "paid completed or ambiguous sessions do not cancel or notify the customer" do
    [ [ "complete", "paid" ], [ "complete", "unpaid" ], [ "expired", "paid" ], [ "open", "paid" ] ].each do |status, payment_status|
      sessions = Minitest::Mock.new
      sessions.expect(:retrieve, stripe_session(status: status, payment_status: payment_status), [ "cs_test_order" ])
      with_stripe_sessions(sessions) do
        assert_no_enqueued_emails { assert_raises(OrderWorkflow::InvalidTransition) { workflow.cancel! } }
      end
      sessions.verify
      assert @order.reload.pending?
    end
  end

  test "network failures on retrieve or expiry never confirm cancellation" do
    [ :retrieve, :expire ].each do |failed_method|
      sessions = Object.new
      sessions.define_singleton_method(:retrieve) { |_| Stripe::StripeObject.construct_from(id: "cs_test_order", status: "open", payment_status: "unpaid") }
      sessions.define_singleton_method(failed_method) { |*| raise Stripe::APIConnectionError, "Simulated network failure" }
      with_stripe_sessions(sessions) do
        assert_no_enqueued_emails { assert_raises(OrderWorkflow::InvalidTransition) { workflow.cancel! } }
      end
      assert @order.reload.pending?
    end
  end

  test "missing Stripe configuration refuses cancellation of a session" do
    Rails.application.config.x.stripe.secret_key = nil
    assert_no_enqueued_emails { assert_raises(OrderWorkflow::InvalidTransition) { workflow.cancel! } }
    assert @order.reload.pending?
  end

  test "payment winning the expiry race is checked again and blocks cancellation" do
    sessions = Object.new
    reads = 0
    sessions.define_singleton_method(:retrieve) do |_|
      reads += 1
      Stripe::StripeObject.construct_from(id: "cs_test_order", status: reads == 1 ? "open" : "complete",
        payment_status: reads == 1 ? "unpaid" : "paid")
    end
    sessions.define_singleton_method(:expire) { |_| raise Stripe::InvalidRequestError.new("Already completed", nil) }
    with_stripe_sessions(sessions) do
      assert_no_enqueued_emails { assert_raises(OrderWorkflow::InvalidTransition) { workflow.cancel! } }
    end
    assert_equal 2, reads
    assert @order.reload.pending?
  end

  test "an expiry race ending in an expired unpaid session can be cancelled" do
    sessions = Object.new
    reads = 0
    sessions.define_singleton_method(:retrieve) do |_|
      reads += 1
      Stripe::StripeObject.construct_from(id: "cs_test_order", status: reads == 1 ? "open" : "expired", payment_status: "unpaid", payment_intent: nil)
    end
    sessions.define_singleton_method(:expire) { |_| raise Stripe::InvalidRequestError.new("Already expired", nil) }
    with_stripe_sessions(sessions) { assert workflow.cancel! }
    assert @order.reload.cancelled?
  end

  test "expired session with an unresolved payment intent cannot be cancelled" do
    %w[processing succeeded requires_action requires_payment_method requires_capture].each do |status|
      sessions = Minitest::Mock.new
      sessions.expect(:retrieve, stripe_session(status: "expired", payment_intent: "pi_test"), [ "cs_test_order" ])
      intents = Minitest::Mock.new
      intents.expect(:retrieve, Stripe::StripeObject.construct_from(status: status), [ "pi_test" ])
      with_stripe_sessions(sessions, payment_intents: intents) do
        assert_no_enqueued_emails { assert_raises(OrderWorkflow::InvalidTransition) { workflow.cancel! } }
      end
      sessions.verify
      intents.verify
      assert @order.reload.pending?
    end
  end

  test "expired session with a cancelled payment intent can be cancelled" do
    sessions = Minitest::Mock.new
    sessions.expect(:retrieve, stripe_session(status: "expired", payment_intent: "pi_test"), [ "cs_test_order" ])
    intents = Minitest::Mock.new
    intents.expect(:retrieve, Stripe::StripeObject.construct_from(status: "canceled"), [ "pi_test" ])
    with_stripe_sessions(sessions, payment_intents: intents) { assert workflow.cancel! }
    assert @order.reload.cancelled?
    sessions.verify
    intents.verify
  end

  test "payment webhook before the final row lock wins over cancellation" do
    verifier = Object.new
    verifier.define_singleton_method(:call) { OrderWorkflow.new(Order.find(@order_id)).mark_paid! }
    verifier.instance_variable_set(:@order_id, @order.id)
    ExpireOrderCheckout.stub(:new, ->(*) { verifier }) do
      assert_enqueued_emails 2 do
        assert_raises(OrderWorkflow::InvalidTransition) { workflow.cancel! }
      end
    end
    assert @order.reload.paid?
    assert_enqueued_email_with OrderMailer, :order_paid, args: [ @order ]
    assert_enqueued_email_with OrderMailer, :admin_order_paid, args: [ @order ]
  end

  test "uncertain session creation blocks cancellation without calling Stripe" do
    @order.update!(stripe_checkout_creation_pending: true)
    with_stripe_sessions(Minitest::Mock.new) do
      assert_no_enqueued_emails { assert_raises(OrderWorkflow::InvalidTransition) { workflow.cancel! } }
    end
    assert @order.reload.pending?
  end

  private

  def workflow
    OrderWorkflow.new(@order)
  end
end
