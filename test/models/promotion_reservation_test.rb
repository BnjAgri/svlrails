require "test_helper"
require_relative "../support/promotion_reservation_helpers"

class PromotionReservationTest < ActiveSupport::TestCase
  include PromotionReservationHelpers

  setup do
    @service = PromotionReservations.new
    @promotion = PromotionCode.create!(code: "MODEL", fixed_amount_cents: 100, active: true)
    @order = reservation_order
    @reservation = reserve
  end

  test "reservation history is readonly and protects both parents against deletion" do
    assert_raises(ActiveRecord::ReadonlyAttributeError) { @reservation.update!(discount_cents: 1) }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { @reservation.update!(customer_email: "other@example.test") }
    assert_not @reservation.destroy
    assert_not @promotion.destroy
    assert_raises(ActiveRecord::DeleteRestrictionError) { @order.destroy! }
  end

  test "SQL uniqueness foreign keys states money email snapshot and transition constraints hold" do
    duplicate = @reservation.dup
    assert_not duplicate.valid?
    assert_raises ActiveRecord::RecordNotUnique do
      PromotionReservation.transaction(requires_new: true) { duplicate.save!(validate: false) }
    end
    [ { status: "unknown" }, { status: "confirmed", confirmed_at: Time.current },
      { status: "released", released_at: Time.current, reason: "expired" }, { status: "review" },
      { discount_cents: -1 }, { customer_email: Arel.sql("' Guest@EXAMPLE.test '") }, { promotion_snapshot: [] },
      { held_at: nil }, { promotion_code_id: -1 }, { order_id: -1 },
      { status: "review", reviewed_at: 1.hour.ago, reason: "invalid timestamp" } ].each do |attributes|
      assert_raises(ActiveRecord::StatementInvalid, attributes.inspect) do
        PromotionReservation.transaction(requires_new: true) do
          PromotionReservation.where(id: @reservation.id).update_all(attributes)
        end
      end
    end
  end
end
