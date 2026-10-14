require "test_helper"
require "minitest/mock"

class OrderMailTransactionTest < ActiveSupport::TestCase
  setup do
    @previous_adapter = OrderMailDeliveryJob.queue_adapter
    OrderMailDeliveryJob.queue_adapter = :solid_queue
    @order = orders(:guest)
  end

  teardown do
    OrderMailDeliveryJob.queue_adapter = @previous_adapter
  end

  test "mail jobs share the order database and roll back with payment" do
    assert_same Order.connection_pool, SolidQueue::Job.connection_pool
    assert_no_difference "SolidQueue::Job.count" do
      Order.transaction(requires_new: true) do
        assert_difference "SolidQueue::Job.count", 2 do
          OrderWorkflow.new(@order).mark_paid!
        end
        raise ActiveRecord::Rollback
      end
    end
    assert @order.reload.pending?
    assert_nil @order.paid_at
  end

  test "failure enqueuing the second mail rolls back payment and the first mail" do
    failed_delivery = Object.new
    def failed_delivery.deliver_later
      raise "Queue failure"
    end
    assert_no_difference "SolidQueue::Job.count" do
      assert_raises(RuntimeError) do
        Order.transaction(requires_new: true) do
          OrderMailer.stub(:admin_order_paid, failed_delivery) do
            OrderWorkflow.new(@order).mark_paid!
          end
        end
      end
    end
    assert @order.reload.pending?
    assert_nil @order.paid_at
  end

  test "outer checkout rollback discards saved order and notifications" do
    product = Product.create!(name: "Transactional item", slug: "transactional-item", price_cents: 100)
    assert_no_difference [ "Order.count", "OrderItem.count", "SolidQueue::Job.count" ] do
      Order.transaction(requires_new: true) do
        assert_difference "SolidQueue::Job.count", 2 do
          CheckoutOrder.new(order: @order.dup, cart: { product.id.to_s => 1 }).call
        end
        raise ActiveRecord::Rollback
      end
    end
  end

  test "admin transitions roll back status timestamps and mail jobs together" do
    [ [ :pending, :cancel! ], [ :paid, :mark_sent! ], [ :sent, :mark_done! ] ].each do |status, action|
      @order.update!(status: status)
      original = @order.attributes
      assert_no_difference "SolidQueue::Job.count" do
        Order.transaction(requires_new: true) do
          assert_difference "SolidQueue::Job.count", 1 do
            OrderWorkflow.new(@order).public_send(action)
          end
          raise ActiveRecord::Rollback
        end
      end
      assert_equal original, @order.reload.attributes
    end
  end

  test "incident and administrative alert roll back together when queue insertion fails" do
    @order.update!(status: :cancelled, stripe_checkout_session_id: "cs_incident", total_cents: 2400)
    event = { "id" => "evt_incident", "type" => "checkout.session.completed", "data" => { "object" => {
      "object" => "checkout.session", "id" => "cs_incident", "mode" => "payment", "payment_status" => "paid",
      "amount_total" => 2400, "currency" => "eur", "metadata" => { "order_id" => @order.id.to_s }
    } } }
    failed_delivery = Object.new
    def failed_delivery.deliver_later
      raise "Simulated queue failure"
    end
    assert_no_difference [ "StripePaymentIncident.count", "SolidQueue::Job.count" ] do
      assert_raises(RuntimeError) do
        OrderMailer.stub(:payment_review_required, ->(*) { failed_delivery }) { ProcessStripeWebhook.new(event).call }
      end
    end
    assert @order.reload.cancelled?
  end
end
