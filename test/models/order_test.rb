require "test_helper"

class OrderTest < ActiveSupport::TestCase
  setup do
    @order = orders(:guest).dup
  end

  test "guest order is valid without a user and defaults to pending with zero amounts" do
    assert @order.valid?
    @order.save!
    assert_nil @order.reload.user_id
    assert @order.pending?
    %i[subtotal_cents discount_cents shipping_cents total_cents].each do |attribute|
      assert_equal 0, Order.new.public_send(attribute)
    end
  end

  test "authenticated order can belong to a user" do
    @order.user = users(:customer)
    @order.save!
    assert_equal users(:customer), @order.reload.user
  end

  test "status enum has the expected values and supports transitions and scopes" do
    expected = { "pending" => 0, "paid" => 1, "sent" => 2, "done" => 3, "cancelled" => 4 }
    assert_equal expected, Order.statuses
    @order.save!
    expected.each do |status, value|
      @order.public_send("#{status}!")
      assert @order.reload.public_send("#{status}?")
      assert_equal value, @order.status_before_type_cast
      assert_includes Order.public_send(status), @order
    end
  end

  test "customer and shipping snapshot fields are required" do
    %i[customer_email shipping_first_name shipping_last_name shipping_address shipping_postcode shipping_city].each do |attribute|
      order = @order.dup
      order.public_send("#{attribute}=", nil)
      assert_not order.valid?
      assert_includes order.errors[attribute], "can't be blank"
    end
  end

  test "all monetary fields reject negative and missing amounts" do
    %i[subtotal_cents discount_cents shipping_cents total_cents].each do |attribute|
      [ -1, nil ].each do |value|
        order = @order.dup
        order.public_send("#{attribute}=", value)
        assert_not order.valid?
        assert order.errors[attribute].any?
      end
    end
  end

  test "order exposes products and destroys its items without destroying products" do
    @order.save!
    product = Product.create!(name: "Sample", slug: "sample", price_cents: 1500)
    item = @order.order_items.create!(product: product, quantity: 1, unit_price_cents: 1200)
    assert_includes @order.products, product

    assert_difference "OrderItem.count", -1 do
      @order.destroy!
    end
    assert_not OrderItem.exists?(item.id)
    assert Product.exists?(product.id)
  end
end
