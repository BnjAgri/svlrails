require "test_helper"

class PromotionCodeRedemptionTest < ActiveSupport::TestCase
  setup do
    @promotion = PromotionCode.create!(code: "HISTORY", discount_percent: "12.5")
    @usage = PromotionCodeRedemption.new(promotion_code: @promotion, order: orders(:guest),
      customer_email: " Guest@EXAMPLE.com ", discount_cents: 125,
      promotion_snapshot: @promotion.commercial_snapshot, confirmed_at: Time.current)
  end

  test "confirmed uses preserve independent snapshots when the original code is changed" do
    original_order = orders(:guest).attributes
    @usage.save!
    assert_equal "guest@example.com", @usage.reload.customer_email
    snapshot = @usage.promotion_snapshot.deep_dup
    @promotion.update!(code: "CHANGED", discount_percent: nil, fixed_amount_cents: 500, active: true)
    assert_equal snapshot, @usage.reload.promotion_snapshot
    assert_equal 125, @usage.discount_cents
    assert_equal original_order, orders(:guest).reload.attributes
    assert_raises(ActiveRecord::ReadonlyAttributeError) { @usage.update!(discount_cents: 1) }
    assert_not @usage.destroy
    assert_not @promotion.destroy
    assert PromotionCode.exists?(@promotion.id)
    assert PromotionCodeRedemption.exists?(@usage.id)
  end

  test "one confirmed promotion per order is protected in the model and database" do
    @usage.save!
    another = @usage.dup
    another.promotion_code = PromotionCode.create!(code: "ANOTHER", fixed_amount_cents: 100)
    assert_not another.valid?
    assert_raises ActiveRecord::RecordNotUnique do
      PromotionCodeRedemption.transaction(requires_new: true) { another.save!(validate: false) }
    end
  end

  test "email amount timestamp and complete commercial snapshot are required" do
    [ { customer_email: "invalid" }, { discount_cents: -1 }, { discount_cents: "1.5" },
      { confirmed_at: nil }, { promotion_snapshot: {} }, { promotion_snapshot: { "code" => "HISTORY", "currency" => "EUR" } } ].each do |attributes|
      usage = @usage.dup
      usage.assign_attributes(attributes)
      assert_not usage.valid?, attributes.inspect
    end
  end
end
