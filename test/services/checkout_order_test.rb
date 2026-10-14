require "test_helper"

class CheckoutOrderTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper
  setup do
    @product = Product.create!(name: "Sample", slug: "sample", price_cents: 1250)
    @order = orders(:guest).dup
    @digest = SecureRandom.hex(32)
    @attempt = CheckoutAttempt.create!(token: SecureRandom.hex(32), session_digest: @digest)
  end

  test "invalid quantities and malformed carts cannot create orders" do
    [ 0, -1, 1.5, "2", nil, 2_147_483_648 ].each do |quantity|
      assert_invalid_cart({ @product.id.to_s => quantity })
    end
    [ nil, {}, [], "invalid", { "invalid" => 1 } ].each do |cart|
      assert_invalid_cart(cart)
    end
  end

  test "subtotal sums multiple products using current database prices" do
    other = Product.create!(name: "Other", slug: "other", price_cents: 333)
    cart = { @product.id.to_s => 2, other.id.to_s => 3 }
    CheckoutOrder.new(order: @order, attempt: @attempt, session_digest: @digest, cart: cart).call
    assert_equal 3499, @order.reload.subtotal_cents
    assert_equal 3499, @order.total_cents
    assert_equal 2, @order.order_items.count
  end

  test "an oversized subtotal is rejected before persisting an order" do
    # Quantity fits its integer column, but the resulting price exceeds the monetary columns.
    assert_invalid_cart({ @product.id.to_s => 2_000_000 })
  end

  test "invalid order leaves no order or items" do
    @order.customer_email = nil
    assert_no_difference [ "Order.count", "OrderItem.count" ] do
      assert_raises ActiveRecord::RecordInvalid do
        CheckoutOrder.new(order: @order, attempt: @attempt, session_digest: @digest, cart: { @product.id.to_s => 1 }).call
      end
    end
  end

  test "failure on a later item rolls back the saved order and earlier item" do
    invalid_product = Product.create!(name: "Invalid", slug: "invalid", price_cents: 100)
    # Simulate inconsistent persisted data to fail item validation after the order and first item save.
    invalid_product.update_columns(price_cents: -1)
    cart = { @product.id.to_s => 1, invalid_product.id.to_s => 1 }
    assert_no_difference [ "Order.count", "OrderItem.count" ] do
      error = assert_raises ActiveRecord::RecordInvalid do
        CheckoutOrder.new(order: @order, attempt: @attempt, session_digest: @digest, cart: cart).call
      end
      assert_instance_of OrderItem, error.record
      assert error.record.errors[:unit_price_cents].any?
    end
    assert_equal({ @product.id.to_s => 1, invalid_product.id.to_s => 1 }, cart)
  end

  test "creating an order queues both notifications and repeating the operation does not" do
    service = CheckoutOrder.new(order: @order, attempt: @attempt, session_digest: @digest, cart: { @product.id.to_s => 2 })
    assert_enqueued_emails(2) { service.call }
    assert_enqueued_email_with OrderMailer, :order_created, args: [ @order ]
    assert_enqueued_email_with OrderMailer, :new_order, args: [ @order ]
    assert_no_enqueued_emails do
      assert_equal @order, service.call
      assert_not service.created?
    end
  end

  test "invalid checkout does not enqueue notifications" do
    @order.customer_email = nil
    assert_no_enqueued_emails do
      assert_raises(ActiveRecord::RecordInvalid) do
        CheckoutOrder.new(order: @order, attempt: @attempt, session_digest: @digest, cart: { @product.id.to_s => 1 }).call
      end
    end
  end

  private

  def assert_invalid_cart(cart)
    assert_no_difference [ "Order.count", "OrderItem.count" ] do
      assert_raises CheckoutOrder::InvalidCart do
        CheckoutOrder.new(order: @order, attempt: @attempt, session_digest: @digest, cart: cart).call
      end
    end
  end
end
