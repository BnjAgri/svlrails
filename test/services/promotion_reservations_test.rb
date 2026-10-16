require "test_helper"
require_relative "../support/promotion_reservation_helpers"

class PromotionReservationsTest < ActiveSupport::TestCase
  include PromotionReservationHelpers
  include ActiveJob::TestHelper

  setup do
    @service = PromotionReservations.new
    @promotion = PromotionCode.create!(code: "RESERVE", discount_percent: "12.5", active: true, max_uses: 2)
    @order = reservation_order
  end

  test "first reservation snapshots the exact contract without changing the order or emitting jobs" do
    before = @order.attributes
    assert_no_enqueued_jobs do
      reservation = reserve
      assert reservation.held?
      assert_equal 438, reservation.discount_cents
      assert_equal @order.promotion_snapshot, reservation.promotion_snapshot
      assert_equal "guest@example.test", reservation.customer_email
      assert_equal before, @order.reload.attributes
      assert_equal 0, PromotionCodeRedemption.count
      assert @service.read(order_id: @order.id).readonly?
    end
  end

  test "held and review use quota while released frees it and confirmed is counted only once" do
    first = reserve
    second_order = reservation_order(email: "second@example.test")
    reserve(second_order)
    candidate = reservation_order(email: "third@example.test")
    assert_invalid(:quota_reached) { reserve(candidate) }
    @service.review!(order_id: @order.id, reason: "payment unknown")
    assert_invalid(:quota_reached) { reserve(candidate) }
    record_test_payment
    assert first.reload.confirmed?
    assert_invalid(:quota_reached) { reserve(candidate) }
    second_order.update!(status: :cancelled)
    @service.release!(order_id: second_order.id, proof: no_checkout_proof, reason: "verified cancellation")
    assert reserve(candidate).held?
  end

  test "all replays retain their original result including after code changes or release" do
    reservation = reserve
    before = reservation.attributes
    @promotion.update!(active: false, max_uses: 1, discount_percent: "50")
    assert_equal before, reserve.attributes
    @order.update!(status: :cancelled)
    released = @service.release!(order_id: @order.id, proof: no_checkout_proof, reason: "cancelled")
    original = released.attributes
    assert_equal original, @service.release!(order_id: @order.id, proof: {}, reason: "duplicate").attributes
    assert_equal original, reserve.attributes
    assert_equal 1, PromotionReservation.count
  end

  test "one order cannot reserve another code even after release" do
    reserve
    another = PromotionCode.create!(code: "SECOND", fixed_amount_cents: 100, active: true)
    assert_invalid(:different_code) { reserve(@order, another) }
    assert_equal 1, PromotionReservation.count
  end

  test "payment replay inserts one historical usage from the reserved snapshot" do
    reservation = reserve
    @promotion.update!(active: false, discount_percent: "99", max_uses: 1)
    2.times do
      Order.transaction do
        record_test_payment
      end
    end
    usage = PromotionCodeRedemption.sole
    assert_equal reservation.promotion_snapshot, usage.promotion_snapshot
    assert_equal 438, usage.discount_cents
    assert_equal usage.id, reservation.reload.promotion_code_redemption_id
    assert_equal 0, PromotionReservation.blocking.count
    assert_invalid(:confirmed_reservation) { @service.release!(order_id: @order.id, proof: no_checkout_proof, reason: "refund") }
    assert_invalid(:confirmed_reservation) { @service.review!(order_id: @order.id, reason: "refund") }
  end

  test "confirmation requires a recorded payment and never revives a cancelled order" do
    reserve
    assert_invalid(:payment_not_recorded) { @service.confirm!(order_id: @order.id) }
    @order.update!(status: :cancelled)
    assert_invalid(:review_required) { @service.confirm!(order_id: @order.id) }
    assert @order.reload.cancelled?
    assert_equal 0, PromotionCodeRedemption.count
  end

  test "late payment after release can be reviewed without a silent extra usage or reopening" do
    reserve
    @order.update!(status: :cancelled)
    released = @service.release!(order_id: @order.id, proof: no_checkout_proof, reason: "verified")
    proof = released.release_proof
    reviewed = @service.review!(order_id: @order.id, reason: "late payment incident")
    assert reviewed.review?
    assert_equal proof, reviewed.release_proof
    assert reviewed.released_at
    assert_equal 1, PromotionReservation.blocking.count
    assert_invalid(:review_required) { @service.confirm!(order_id: @order.id) }
    assert @order.reload.cancelled?
    assert_equal 0, PromotionCodeRedemption.count
  end

  test "release requires cancellation and current nonpayment evidence not an elapsed deadline" do
    reserve(check_after: 1.hour.ago)
    assert_equal [ @order.id ], PromotionReservation.due_for_check.pluck(:order_id)
    assert_invalid(:cancellation_required) { @service.release!(order_id: @order.id, proof: no_checkout_proof, reason: "expired locally") }
    @order.update!(status: :cancelled, stripe_checkout_session_id: "cs_test")
    [ {}, no_checkout_proof, expired_checkout_proof.merge("checkout_session_id" => "cs_old"),
      expired_checkout_proof.merge("payment_status" => "paid"),
      expired_checkout_proof.merge("checked_at" => 1.hour.ago.iso8601(6)),
      expired_checkout_proof.merge("checked_at" => 1.hour.from_now.iso8601(6)),
      expired_checkout_proof.merge("payment_intent_id" => "pi_test", "payment_intent_status" => "processing") ].each do |proof|
      assert_invalid(:invalid_proof) { @service.release!(order_id: @order.id, proof: proof, reason: "unsafe") }
      assert @service.read(order_id: @order.id).held?
    end
    released = @service.release!(order_id: @order.id, proof: expired_checkout_proof.merge(
      "payment_intent_id" => "pi_test", "payment_intent_status" => "canceled"), reason: "Stripe verified")
    assert released.released?
    assert_empty PromotionReservation.due_for_check
  end

  test "uncertain creation existing payment or unresolved incident prevents release" do
    reserve
    @order.update!(status: :cancelled)
    [ { stripe_checkout_creation_pending: true }, { stripe_checkout_creation_started_at: Time.current },
      { stripe_payment_intent_id: "pi_unknown" }, { paid_at: Time.current } ].each do |attributes|
      @order.update!(attributes)
      assert_invalid(:payment_uncertain) { @service.release!(order_id: @order.id, proof: no_checkout_proof, reason: "unsafe") }
      @order.update!(attributes.transform_values { |value| value == true ? false : nil })
    end
    @order.stripe_payment_incidents.create!(stripe_event_id: "evt_late", event_type: "checkout.session.completed",
      checkout_session_id: "cs_late", amount_cents: @order.total_cents, currency: "eur")
    assert_invalid(:payment_uncertain) { @service.release!(order_id: @order.id, proof: no_checkout_proof, reason: "unsafe") }
  end

  test "normalized email has one capacity across reservations and confirmed history" do
    @promotion.update!(once_per_customer: true, max_uses: nil)
    @order = reservation_order(email: " Guest@Example.test ")
    reserve
    same = reservation_order(email: "guest@example.test")
    distinct = reservation_order(email: "guest+other@example.test")
    assert_invalid(:already_used) { reserve(same) }
    assert reserve(distinct).held?
    record_test_payment
    assert_invalid(:already_used) { reserve(same) }
    assert_equal "guest@example.test", PromotionCodeRedemption.sole.customer_email
  end

  test "historic confirmed uses reduce the same global and email capacity" do
    @promotion.update!(max_uses: 1)
    @order = reservation_order
    PromotionCodeRedemption.create!(promotion_code: @promotion, order: orders(:guest),
      customer_email: @order.customer_email, discount_cents: 100,
      promotion_snapshot: @promotion.commercial_snapshot, confirmed_at: Time.current)
    assert_invalid(:quota_reached) { reserve }
    @promotion.update!(max_uses: nil, once_per_customer: true)
    @order = reservation_order
    assert_invalid(:already_used) { reserve }
  end

  test "disabled expired future and changed contracts refuse new reservations while old holds survive" do
    original = reserve
    candidate = reservation_order
    @promotion.update!(active: false)
    assert_invalid(:inactive_code) { reserve(candidate) }
    @promotion.update!(active: true, starts_at: 1.hour.from_now)
    assert_invalid(:not_started) { reserve(candidate) }
    @promotion.update!(starts_at: nil, ends_at: 1.second.ago)
    assert_invalid(:expired) { reserve(candidate) }
    @promotion.update!(ends_at: nil, discount_percent: "50")
    assert_invalid(:conditions_changed) { reserve(candidate) }
    assert_equal original.id, reserve.id
    assert_equal 438, record_test_payment.discount_cents
  end

  test "lowering quota blocks new orders and honors granted reservations" do
    reserve
    second = reservation_order(email: "other@example.test")
    reserve(second)
    @promotion.update!(max_uses: 1)
    candidate = reservation_order(email: "third@example.test")
    assert_invalid(:quota_reached) { reserve(candidate) }
    assert record_test_payment.confirmed?
    assert record_test_payment(second).confirmed?
    assert_equal 2, PromotionCodeRedemption.count
  end

  test "outer transaction rollback removes new order attempt association hold and confirmation together" do
    original_count = Order.count
    attempt = CheckoutAttempt.create!(token: "reservation-rollback", session_digest: "test")
    assert_raises RuntimeError do
      Order.transaction do
        order = reservation_order
        attempt.update!(order: order)
        reserve(order)
        record_test_payment(order)
        raise "simulated failure after confirmation"
      end
    end
    assert_equal original_count, Order.count
    assert_nil attempt.reload.order_id
    assert_equal 0, PromotionReservation.count
    assert_equal 0, PromotionCodeRedemption.count
  end

  test "failed ledger write rolls back payment in the caller transaction" do
    reserve
    assert_raises RuntimeError do
      PromotionCodeRedemption.stub(:create!, ->(**) { raise "ledger failure" }) do
        Order.transaction { record_test_payment }
      end
    end
    assert @order.reload.pending?
    assert @service.read(order_id: @order.id).held?
    assert_equal 0, PromotionCodeRedemption.count
  end

  test "failed reservation transition rolls back the ledger even if the caller rescues" do
    reserve
    @order.update!(status: :paid, paid_at: Time.current)
    Order.transaction do
      # This trigger tests a real SQL failure AFTER the ledger has been inserted.
      Order.connection.execute(<<~SQL)
        CREATE FUNCTION pg_temp.reject_promotion_confirmation() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN RAISE EXCEPTION 'simulated transition failure'; END; $$;
        CREATE TRIGGER reject_confirmation BEFORE UPDATE ON promotion_reservations
        FOR EACH ROW EXECUTE FUNCTION pg_temp.reject_promotion_confirmation();
      SQL
      assert_raises(ActiveRecord::StatementInvalid) { @service.confirm!(order_id: @order.id) }
      assert_equal 0, PromotionCodeRedemption.count
      assert @service.read(order_id: @order.id).held?
    end
    assert_equal 0, PromotionCodeRedemption.count
    assert @service.read(order_id: @order.id).held?
  end

  test "new order and reservation can be prepared under the 21I new-order lock sequence" do
    attempt = CheckoutAttempt.create!(token: "new-order-reservation", session_digest: "test")
    before = Order.count
    Order.transaction do
      attempt.lock!
      @promotion.lock!
      # 21O will lock/reload Products and calculate the final quote at this point.
      order = reservation_order
      reserve(order)
      attempt.update!(order: order)
    end
    assert_equal before + 1, Order.count
    assert_equal attempt.reload.order_id, PromotionReservation.sole.order_id
    assert_equal 0, PromotionCodeRedemption.count
  end

  test "confirmation links a matching existing ledger entry and rejects an inconsistent one" do
    reservation = reserve
    @order.update!(status: :paid, paid_at: Time.current)
    usage = PromotionCodeRedemption.create!(promotion_code: @promotion, order: @order,
      customer_email: "wrong@example.test", discount_cents: reservation.discount_cents,
      promotion_snapshot: reservation.promotion_snapshot, confirmed_at: @order.paid_at)
    assert_invalid(:ledger_mismatch) { @service.confirm!(order_id: @order.id) }
    assert @service.read(order_id: @order.id).held?
    # Test-only SQL repair of the deliberately inconsistent test ledger.
    PromotionCodeRedemption.where(id: usage.id).update_all(customer_email: reservation.customer_email)
    confirmed = @service.confirm!(order_id: @order.id)
    assert_equal usage.id, confirmed.promotion_code_redemption_id
    assert_equal 1, PromotionCodeRedemption.count
  end

  test "review replay is idempotent and leaves capacity blocked after its deadline" do
    reserve
    deadline = 1.hour.ago.change(usec: 0)
    first = @service.review!(order_id: @order.id, reason: "uncertain", check_after: deadline)
    second = @service.review!(order_id: @order.id, reason: "uncertain", check_after: deadline)
    assert_equal first.reload.attributes, second.attributes
    assert_equal [ first.id ], PromotionReservation.due_for_check.pluck(:id)
    assert_equal 1, PromotionReservation.blocking.count
  end

  test "legacy orders remain unchanged and cannot acquire a new reservation" do
    order = orders(:guest)
    before = order.attributes
    assert_invalid(:invalid_order) { reserve(order) }
    assert_equal before, order.reload.attributes
    assert_nil order.promotion_reservation
  end
end
