require "test_helper"

class OrderWorkflowTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    @order = orders(:guest)
    @workflow = OrderWorkflow.new(@order)
  end

  test "payment queues customer and admin messages only once" do
    freeze_time do
      assert_enqueued_emails 2 do
        assert @workflow.mark_paid!(payment_intent_id: "pi_paid")
      end
      assert_enqueued_email_with OrderMailer, :order_paid, args: [ @order ]
      assert_enqueued_email_with OrderMailer, :admin_order_paid, args: [ @order ]
      assert_equal Time.current, @order.reload.paid_at
      assert_equal "pi_paid", @order.stripe_payment_intent_id
      original = @order.attributes
      assert_no_enqueued_emails { assert_not @workflow.mark_paid!(payment_intent_id: "pi_other") }
      assert_equal original, @order.reload.attributes
    end
  end

  test "shipping and completion queue the appropriate customer message once" do
    @order.update!(status: :paid)
    freeze_time do
      assert_enqueued_email_with OrderMailer, :order_sent, args: [ @order ] do
        assert @workflow.mark_sent!
      end
      assert @order.reload.sent?
      assert_equal Time.current, @order.sent_at
      original = @order.attributes
      assert_no_enqueued_emails { assert_not @workflow.mark_sent! }
      assert_equal original, @order.reload.attributes

      assert_enqueued_email_with OrderMailer, :order_done, args: [ @order ] do
        assert @workflow.mark_done!
      end
      assert @order.reload.done?
      assert_equal Time.current, @order.completed_at
      original = @order.attributes
      assert_no_enqueued_emails { assert_not @workflow.mark_done! }
      assert_equal original, @order.reload.attributes
    end
  end

  test "pending orders can be cancelled once" do
    assert_enqueued_email_with OrderMailer, :order_cancelled, args: [ @order ] do
      assert @workflow.cancel!
    end
    assert @order.reload.cancelled?
    assert_no_enqueued_emails { assert_not @workflow.cancel! }
  end

  test "paid orders cannot be cancelled" do
    @order.update!(status: :paid)
    assert_no_enqueued_emails do
      assert_raises(OrderWorkflow::InvalidTransition) { @workflow.cancel! }
    end
    assert @order.reload.paid?
  end

  test "invalid transitions do not change orders or enqueue messages" do
    assert_no_enqueued_emails do
      assert_raises(OrderWorkflow::InvalidTransition) { @workflow.mark_sent! }
      assert_raises(OrderWorkflow::InvalidTransition) { @workflow.mark_done! }
      assert @order.reload.pending?
      @order.update!(status: :done)
      assert_raises(OrderWorkflow::InvalidTransition) { @workflow.cancel! }
      assert_raises(OrderWorkflow::InvalidTransition) { @workflow.mark_sent! }
      assert_not @workflow.mark_paid!
      assert @order.reload.done?
    end
  end

  test "direct model saves do not send notifications" do
    assert_no_enqueued_emails do
      other = @order.dup
      other.save!
      other.update!(status: :paid)
    end
  end

  test "normal paid sent done flow still sends exactly its existing notifications" do
    assert @order.pending?
    assert_enqueued_emails 4 do
      assert @workflow.mark_paid!(payment_intent_id: "pi_normal")
      assert @workflow.mark_sent!
      assert @workflow.mark_done!
    end
    assert @order.reload.done?
    assert @order.paid_at.present?
    assert @order.sent_at.present?
    assert @order.completed_at.present?
    assert_not @order.payment_review_required?
  end
end
