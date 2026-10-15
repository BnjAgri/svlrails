require "test_helper"

class OrderItemTest < ActiveSupport::TestCase
  setup do
    @product = Product.create!(name: "Sample", slug: "sample", price_cents: 1500)
    @item = OrderItem.new(order: orders(:guest), product: @product, quantity: 1, unit_price_cents: 1200)
  end

  test "quantity must be a positive integer" do
    [ nil, -1, 0, 1.5 ].each do |quantity|
      @item.quantity = quantity
      assert_not @item.valid?
      assert @item.errors[:quantity].any?
    end
    @item.quantity = 1
    assert @item.valid?
  end

  test "unit price must be a nonnegative integer" do
    [ nil, -1, 1.5 ].each do |price|
      @item.unit_price_cents = price
      assert_not @item.valid?
      assert @item.errors[:unit_price_cents].any?
    end
    @item.unit_price_cents = 0
    assert @item.valid?
  end

  test "order and product are required" do
    @item.order = nil
    @item.product = nil
    assert_not @item.valid?
    assert_includes @item.errors[:order], "must exist"
    assert_includes @item.errors[:product], "must exist"
  end

  test "duplicate product in the same order is rejected" do
    @item.save!
    duplicate = @item.dup
    assert_not duplicate.valid?
    assert_includes duplicate.errors[:product_id], "has already been taken"
  end

  test "database rejects duplicate products in an order when validations are bypassed" do
    @item.save!
    assert_raises ActiveRecord::RecordNotUnique do
      OrderItem.transaction(requires_new: true) do
        @item.dup.save!(validate: false)
      end
    end
  end

  test "same product can appear in different orders" do
    @item.save!
    other_order = orders(:guest).dup
    other_order.save!
    other_item = @item.dup
    other_item.order = other_order
    assert other_item.valid?
    other_item.save!
    assert_equal @product, other_item.reload.product
  end

  test "applied unit price is preserved when product price changes" do
    @item.save!
    @product.update!(price_cents: 2500)
    assert_equal 1200, @item.reload.unit_price_cents
  end

  test "new lines capture the product designation and preserve it after catalogue changes" do
    original_order = @item.order.attributes
    @item.product_name = "Untrusted name"
    @item.save!
    assert_equal "Sample", @item.reload.product_name
    original_item = @item.attributes
    @product.update!(name: "Renamed", active: false, price_cents: 9999)
    assert_equal "Sample", @item.reload.display_product_name
    assert_equal original_item, @item.attributes
    assert_equal original_order, @item.order.reload.attributes
    assert_raises(ActiveRecord::ReadonlyAttributeError) { @item.update!(product_name: "Replacement") }
  end

  test "legacy fallback is explicitly uncertain and never backfills the snapshot" do
    @item.save!
    OrderItem.where(id: @item.id).update_all(product_name: nil)
    @item.reload
    @product.update!(name: "Current name", active: false)
    assert_equal "Current name (nom actuel du catalogue ; désignation historique non enregistrée)", @item.display_product_name
    assert @item.update(quantity: 2)
    assert_nil @item.reload.product_name
    assert_equal 1200, @item.unit_price_cents
  end
end
