require "test_helper"

class OrderMailerTest < ActionMailer::TestCase
  setup do
    @order = orders(:guest)
    product = Product.create!(name: "Mail sample", slug: "mail-sample", price_cents: 9999)
    @order.order_items.create!(product: product, quantity: 2, unit_price_cents: 1250)
    @order.update!(subtotal_cents: 2500, total_cents: 2500)
    @config = Rails.application.config.x.order_email
    @previous_admin, @previous_from = @config.admin_email, @config.from
    @config.admin_email = "admin@example.test"
    @config.from = "shop@example.test"
  end

  teardown do
    @config.admin_email, @config.from = @previous_admin, @previous_from
  end

  test "all customer emails use the order recipient and include reference total and event message" do
    {
      order_created: "awaiting payment", order_paid: "Payment confirmed",
      order_sent: "has been shipped", order_done: "is completed", order_cancelled: "has been cancelled"
    }.each do |method, message|
      email = OrderMailer.public_send(method, @order)
      assert_equal [ @order.customer_email ], email.to
      assert_equal [ "shop@example.test" ], email.from
      assert_includes email.subject, "Order ##{@order.id}"
      assert_includes email.body.decoded, "Order ##{@order.id}"
      assert_includes email.body.decoded, "25.00 EUR"
      assert_includes email.body.decoded, message
    end
  end

  test "created email includes stored item prices address and current status" do
    body = OrderMailer.order_created(@order).body.decoded
    assert_includes body, "Mail sample: 2 x 12.50 EUR = 25.00 EUR"
    assert_includes body, "Current status: pending"
    [ @order.shipping_first_name, @order.shipping_last_name, @order.shipping_address,
      @order.shipping_postcode, @order.shipping_city ].each { |value| assert_includes body, value }
    assert_not_includes body, "99.99"
  end

  test "admin notifications use configured recipient and include customer reference and total" do
    { new_order: "new pending order", admin_order_paid: "Payment received" }.each do |method, message|
      email = OrderMailer.public_send(method, @order)
      assert_equal [ "admin@example.test" ], email.to
      assert_includes email.body.decoded, message
      assert_includes email.body.decoded, @order.customer_email
      assert_includes email.body.decoded, "Order ##{@order.id}"
      assert_includes email.body.decoded, "25.00 EUR"
    end
  end

  test "queued delivery renders and delivers through the test transport" do
    assert_emails 2 do
      perform_enqueued_jobs do
        OrderMailer.order_created(@order).deliver_later
        OrderMailer.new_order(@order).deliver_later
      end
    end
  end

  test "missing admin configuration fails visibly instead of silently dropping mail" do
    @config.admin_email = nil
    assert_raises(ArgumentError) { OrderMailer.new_order(@order).message }
  end

  test "missing sender configuration fails visibly" do
    @config.from = nil
    assert_raises(ArgumentError) { OrderMailer.order_paid(@order).message }
  end

  test "payment incident email is administrative and includes reconciliation identifiers" do
    @order.update!(status: :cancelled)
    incident = @order.stripe_payment_incidents.create!(stripe_event_id: "evt_review", event_type: "checkout.session.completed",
      checkout_session_id: "cs_review", payment_intent_id: "pi_review", amount_cents: 2500, currency: "eur")
    email = OrderMailer.payment_review_required(incident)
    assert_equal [ "admin@example.test" ], email.to
    %w[evt_review cs_review pi_review cancelled].each { |value| assert_includes email.body.decoded, value }
    assert_includes email.body.decoded, "25.00 EUR"
    assert_includes email.body.decoded, "Do not ship or assume a refund"
  end

  test "all notifications use historical names after product rename and deactivation" do
    item = @order.order_items.sole
    original = @order.attributes
    item.product.update!(name: "Changed product", active: false, price_cents: 100)
    %i[order_created order_paid order_sent order_done order_cancelled new_order admin_order_paid].each do |method|
      body = OrderMailer.public_send(method, @order).body.decoded
      assert_includes body, "Mail sample: 2 x 12.50 EUR = 25.00 EUR"
      assert_not_includes body, "Changed product"
    end
    assert_equal original, @order.reload.attributes
  end

  test "legacy notifications explicitly label the current catalogue name without backfill" do
    item = @order.order_items.sole
    OrderItem.where(id: item.id).update_all(product_name: nil)
    body = OrderMailer.order_created(@order).body.decoded
    assert_includes body, "Mail sample (nom actuel du catalogue ; désignation historique non enregistrée)"
    assert_includes body, "2 x 12.50 EUR = 25.00 EUR"
    assert_nil item.reload.product_name
  end
end
