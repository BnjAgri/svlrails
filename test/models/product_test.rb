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
  test "SKU defaults from slug and must be unique in the model and database" do
    @product.save!
    assert_equal "SAMPLE-PRODUCT", @product.sku
    duplicate = Product.new(name: "Other", slug: "other", sku: @product.sku, price_cents: 100)
    assert_not duplicate.valid?
    assert_includes duplicate.errors[:sku], "has already been taken"
    assert_raises ActiveRecord::RecordNotUnique do
      Product.transaction(requires_new: true) { duplicate.save!(validate: false) }
    end
  end

  test "price and weights require integers and shipping covers net weight" do
    [ "1.5", -1, nil ].each do |value|
      @product.price_cents = value
      assert_not @product.valid?
    end
    @product.price_cents = 1750
    [ :net_weight_grams, :shipping_weight_grams ].each do |field|
      [ -1, 0, "1.5" ].each do |value|
        @product.public_send("#{field}=", value)
        assert_not @product.valid?
      end
      @product.public_send("#{field}=", nil)
    end
    @product.assign_attributes(net_weight_grams: 250, shipping_weight_grams: 249)
    assert_not @product.valid?
    @product.shipping_weight_grams = 289
    assert @product.valid?
  end

  test "image URLs require HTTPS without credentials and Cloudinary is accepted" do
    [ "javascript:alert(1)", "http://example.com/image.jpg", "https://user:pass@example.com/a", "invalid" ].each do |url|
      @product.image_url = url
      assert_not @product.valid?
    end
    @product.image_url = "https://res.cloudinary.com/demo/image/upload/sample.jpg"
    assert @product.valid?
  end

  test "legacy products can be updated without backfilling SKU or commercial details" do
    @product.save!
    @product.update_column(:sku, nil)
    assert @product.reload.update(price_cents: 1750, active: false)
    assert_nil @product.sku
  end
  test "purchase availability is separate from public visibility" do
    @product.save!
    assert_not @product.temporarily_unavailable?
    assert @product.purchasable?
    @product.update!(temporarily_unavailable: true)
    assert_includes Product.publicly_visible, @product
    assert_not_includes Product.purchasable, @product
    assert_not @product.purchasable?
    @product.update!(active: false, temporarily_unavailable: false)
    assert_not_includes Product.publicly_visible, @product
    assert_not @product.purchasable?
  end

  test "temporary availability must be a boolean" do
    @product.temporarily_unavailable = nil
    assert_not @product.valid?
    assert @product.errors[:temporarily_unavailable].any?
  end
end
