require "test_helper"

class PricingRuleTest < ActiveSupport::TestCase
  test "product and pricing fields are optional and active defaults to true" do
    rule = PricingRule.create!

    assert_nil rule.reload.product
    assert_equal true, rule.active
    %i[min_quantity min_amount_cents discount_percent fixed_price_cents].each do |attribute|
      assert_nil rule.public_send(attribute)
    end
  end

  test "rule can belong to a product" do
    product = Product.create!(name: "Sample product", slug: "sample-product", price_cents: 1500)
    rule = PricingRule.create!(product: product, min_quantity: 2, discount_percent: 12.5)

    assert_equal product, rule.reload.product
    assert_includes product.pricing_rules, rule
    assert_equal BigDecimal("12.5"), rule.discount_percent
  end

  test "discount percent must be between zero and one hundred" do
    [ -0.01, 100.01 ].each do |value|
      rule = PricingRule.new(discount_percent: value)
      assert_not rule.valid?
      assert rule.errors[:discount_percent].any?
    end

    [ 0, 100 ].each do |value|
      assert PricingRule.new(discount_percent: value).valid?
    end
  end

  test "fixed price cannot be negative" do
    rule = PricingRule.new(fixed_price_cents: -1)
    assert_not rule.valid?
    assert_includes rule.errors[:fixed_price_cents], "must be greater than or equal to 0"
    assert PricingRule.new(fixed_price_cents: 0).valid?
  end

  test "minimum quantity must be positive" do
    [ -1, 0 ].each do |value|
      rule = PricingRule.new(min_quantity: value)
      assert_not rule.valid?
      assert_includes rule.errors[:min_quantity], "must be greater than 0"
    end
    assert PricingRule.new(min_quantity: 1).valid?
  end

  test "minimum amount cannot be negative" do
    rule = PricingRule.new(min_amount_cents: -1)
    assert_not rule.valid?
    assert_includes rule.errors[:min_amount_cents], "must be greater than or equal to 0"
    assert PricingRule.new(min_amount_cents: 0).valid?
  end
end
