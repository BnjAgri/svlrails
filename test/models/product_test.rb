require "test_helper"

class ProductTest < ActiveSupport::TestCase
  setup do
    @product = Product.new(name: "Sample product", slug: "sample-product", price_cents: 1500)
  end

  test "valid product persists and defaults to active" do
    assert @product.valid?
    @product.save!
    assert_equal true, @product.reload.active
  end

  test "name slug and price are required" do
    product = Product.new
    assert_not product.valid?
    %i[name slug price_cents].each do |attribute|
      assert_includes product.errors[attribute], "can't be blank"
    end
  end

  test "duplicate slug is rejected" do
    @product.save!
    duplicate = @product.dup
    assert_not duplicate.valid?
    assert_includes duplicate.errors[:slug], "has already been taken"
  end

  test "database rejects duplicate slugs when validations are bypassed" do
    @product.save!
    assert_raises ActiveRecord::RecordNotUnique do
      Product.transaction(requires_new: true) do
        @product.dup.save!(validate: false)
      end
    end
  end

  test "negative price is rejected and zero is allowed" do
    @product.price_cents = -1
    assert_not @product.valid?
    assert_includes @product.errors[:price_cents], "must be greater than or equal to 0"

    @product.price_cents = 0
    assert @product.valid?
  end

  test "destroying a product destroys its pricing rules and preserves global rules" do
    @product.save!
    rule = @product.pricing_rules.create!(discount_percent: 10)
    global_rule = PricingRule.create!(discount_percent: 5)

    assert_difference "PricingRule.count", -1 do
      @product.destroy!
    end
    assert_not PricingRule.exists?(rule.id)
    assert PricingRule.exists?(global_rule.id)
  end
end
