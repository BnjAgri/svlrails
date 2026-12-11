require "test_helper"

class PromotionCodeTest < ActiveSupport::TestCase
  setup do
    @promotion = PromotionCode.new(code: "  bienvenue_10  ", discount_percent: "10")
  end

  test "normalizes code and defaults to inactive without altering the entered discount" do
    @promotion.save!
    assert_equal "BIENVENUE_10", @promotion.reload.code
    assert_not @promotion.active?
    assert_equal BigDecimal("10"), @promotion.discount_percent
  end

  test "code uniqueness ignores case and surrounding whitespace" do
    @promotion.save!
    duplicate = PromotionCode.new(code: " bienvenue_10 ", fixed_amount_cents: 500)
    assert_not duplicate.valid?
    assert duplicate.errors[:code].any?
    assert_raises ActiveRecord::RecordNotUnique do
      PromotionCode.transaction(requires_new: true) do
        PromotionCode.insert_all!([ { code: "bienvenue_10", discount_percent: 5, active: false, once_per_customer: false,
          created_at: Time.current, updated_at: Time.current } ])
      end
    end
  end

  test "exactly one positive discount is required" do
    [ {}, { discount_percent: 0 }, { discount_percent: -1 }, { discount_percent: "100.01" },
      { fixed_amount_cents: 0 }, { fixed_amount_cents: -1 }, { fixed_amount_cents: "1.5" },
      { discount_percent: 10, fixed_amount_cents: 500 }, { discount_percent: "invalid" } ].each do |attributes|
      promotion = PromotionCode.new({ code: "INVALID" }.merge(attributes))
      assert_not promotion.valid?, attributes.inspect
    end
    [ { discount_percent: 100 }, { discount_percent: "0.125" }, { fixed_amount_cents: 1 } ].each do |attributes|
      assert PromotionCode.new({ code: "VALID" }.merge(attributes)).valid?, attributes.inspect
    end
  end

  test "dates optional bounds booleans and integral limits are validated on the server" do
    [ { ends_at: 1.day.ago, starts_at: Time.current }, { starts_at: "not a date" },
      { ends_at: "not a date" }, { minimum_subtotal_cents: -1 }, { minimum_subtotal_cents: "1.5" },
      { max_uses: 0 }, { max_uses: "1.5" }, { max_uses: 2_147_483_648 }, { active: nil },
      { once_per_customer: nil }, { fixed_amount_cents: 2_147_483_648, discount_percent: nil } ].each do |attributes|
      promotion = PromotionCode.new({ code: "VALIDATE", discount_percent: 10 }.merge(attributes))
      assert_not promotion.valid?, attributes.inspect
    end
    @promotion.minimum_subtotal_cents = 0
    assert @promotion.valid?
  end

  test "database rejects invalid discount combinations without relying on validations" do
    @promotion.save!
    [ { discount_percent: nil, fixed_amount_cents: nil }, { discount_percent: 20, fixed_amount_cents: 500 },
      { discount_percent: 101 }, { discount_percent: 0 } ].each do |attributes|
      assert_raises ActiveRecord::StatementInvalid do
        PromotionCode.transaction(requires_new: true) { @promotion.update_columns(attributes) }
      end
      @promotion.reload
    end
  end
end
