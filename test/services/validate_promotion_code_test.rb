require "test_helper"

class ValidatePromotionCodeTest < ActiveSupport::TestCase
  setup do
    @promotion = PromotionCode.create!(code: "FERME", discount_percent: "10", active: true)
    @product = Product.create!(name: "Test", slug: "promotion-test", price_cents: 1750)
    @items = { @product.id.to_s => 2 }
    @now = Time.zone.parse("2026-10-15 12:00:00")
  end

  test "percentage quote uses database prices and a normalized single code without consuming quota" do
    result = nil
    original = [ @product.attributes, orders(:guest).attributes, @promotion.attributes ]
    assert_no_difference [ "PromotionCodeRedemption.count", "Order.count", "OrderItem.count" ] do
      2.times { result = validate(code: " ferme ") }
    end
    assert result.success?
    assert_equal [ 3500, 350, 3150 ], [ result.subtotal_cents, result.discount_cents, result.discounted_subtotal_cents ]
    assert_equal "10.0", result.snapshot.fetch("discount_percent")
    assert_equal "FERME", result.snapshot.fetch("code")
    assert_equal original, [ @product.reload.attributes, orders(:guest).reload.attributes, @promotion.reload.attributes ]
    assert_equal :unknown_code, validate(code: "FERME,SECOND").error_code
    assert_equal :unknown_code, validate(code: [ "FERME", "SECOND" ]).error_code
  end

  test "fixed reduction is capped at eligible subtotal and never produces a negative total" do
    @promotion.update!(discount_percent: nil, fixed_amount_cents: 500)
    result = validate
    assert_equal [ 500, 3000 ], [ result.discount_cents, result.discounted_subtotal_cents ]
    @promotion.update!(fixed_amount_cents: 5000)
    result = validate
    assert result.success?
    assert_equal [ 3500, 0 ], [ result.discount_cents, result.discounted_subtotal_cents ]
    @product.update!(price_cents: 0)
    result = validate
    assert_equal [ 0, 0 ], [ result.discount_cents, result.discounted_subtotal_cents ]
  end

  test "paillettes lot pricing precedes the code and its minimum" do
    @product.update!(sku: "SVL-PAIL-S100")
    @items = { @product.id.to_s => 10 }
    result = validate
    assert result.success?
    assert_equal [ 15000, 1500, 13500 ], [ result.subtotal_cents, result.discount_cents, result.discounted_subtotal_cents ]
    @promotion.update!(minimum_subtotal_cents: 16000)
    assert_equal :insufficient_subtotal, validate.error_code
  end

  test "percentage half cents round half up once on the subtotal using exact decimals" do
    @product.update!(price_cents: 1)
    @promotion.update!(discount_percent: "50")
    assert_equal 1, validate(items: { @product.id => 1 }).discount_cents
    @promotion.update!(discount_percent: "12.5")
    @product.update!(price_cents: 100)
    assert_equal 13, validate(items: { @product.id => 1 }).discount_cents
    assert_equal 25, validate(items: { @product.id => 2 }).discount_cents
    @promotion.update!(discount_percent: 100)
    assert_equal 200, validate(items: { @product.id => 2 }).discount_cents
  end

  test "all purchasable products are eligible but inactive unavailable and unknown products are rejected" do
    another = Product.create!(name: "Another", slug: "another-promotion", price_cents: 333)
    result = validate(items: @items.merge(another.id => 3))
    assert_equal 4499, result.subtotal_cents
    assert_equal 450, result.discount_cents
    [ { active: false }, { active: true, temporarily_unavailable: true } ].each do |attributes|
      @product.update!(attributes)
      assert_equal :unavailable_products, validate.error_code
    end
    assert_equal :unavailable_products, validate(items: { 2_147_483_647 => 1 }).error_code
  end

  test "invalid quantities carts and storage overflow are rejected" do
    [ nil, {}, [], { @product.id => 0 }, { @product.id => -1 }, { @product.id => "2" },
      { @product.id => 1.5 }, { @product.id => 2_147_483_648 }, { @product.id => 1, @product.id.to_s => 1 },
      { "invalid" => 1 }, { @product.id => 2_147_483_647 } ].each do |items|
      result = validate(items: items)
      assert_not result.success?, items.inspect
      assert_equal :invalid_cart, result.error_code
    end
  end

  test "unknown inactive and out of date codes return actionable business errors" do
    assert_equal :unknown_code, validate(code: "ABSENT").error_code
    assert_equal :unknown_code, validate(code: nil).error_code
    @promotion.update!(active: false)
    assert_equal :inactive_code, validate.error_code
    @promotion.update!(active: true, starts_at: @now + 1.hour)
    assert_equal :not_started, validate.error_code
    @promotion.update!(starts_at: @now, ends_at: @now + 1.hour)
    assert validate.success?
    assert_equal :expired, validate(at: @now + 1.hour).error_code
    @promotion.update!(starts_at: nil, ends_at: @now - 1.second)
    assert_equal :expired, validate.error_code
  end

  test "minimum is checked on products before reduction with equality accepted" do
    @promotion.update!(minimum_subtotal_cents: 3501)
    result = validate
    assert_equal :insufficient_subtotal, result.error_code
    assert_includes result.message, "insuffisant"
    @promotion.update!(minimum_subtotal_cents: 3500)
    result = validate
    assert result.success?
    assert_equal 3150, result.discounted_subtotal_cents
  end

  test "global quota counts confirmed ledger entries without writes on validation" do
    @promotion.update!(max_uses: 1)
    assert validate.success?
    confirm_usage
    result = validate
    assert_equal :quota_reached, result.error_code
    assert_includes result.message, "maximal"
    assert_equal 1, @promotion.redemptions.count
  end

  test "once per customer requires an email and compares normalized addresses without exposing other clients" do
    @promotion.update!(once_per_customer: true)
    assert_equal :customer_required, validate.error_code
    assert_equal :customer_required, validate(customer_email: "invalid").error_code
    confirm_usage(customer_email: " Client@Example.com ")
    assert_equal :already_used, validate(customer_email: " CLIENT@example.COM ").error_code
    result = validate(customer_email: "another@example.com")
    assert result.success?
    assert_not_includes result.message, "client@example.com"
    @promotion.update!(once_per_customer: false)
    assert validate(customer_email: "client@example.com").success?
  end

  private

  def validate(**options)
    ValidatePromotionCode.new(**{ code: "FERME", items: @items, at: @now }.merge(options)).call
  end

  def confirm_usage(customer_email: "client@example.com")
    @promotion.redemptions.create!(order: orders(:guest), customer_email: customer_email,
      discount_cents: 350, promotion_snapshot: @promotion.commercial_snapshot, confirmed_at: @now)
  end
end
