require "test_helper"
require "timeout"
require_relative "../support/promotion_reservation_helpers"

class PromotionReservationConcurrencyTest < ActiveSupport::TestCase
  include PromotionReservationHelpers
  self.use_transactional_tests = false

  setup do
    @service = PromotionReservations.new
    @promotion = PromotionCode.create!(code: "CONCURRENT", fixed_amount_cents: 100, active: true, max_uses: 1)
    @order = reservation_order
    @other = reservation_order(email: "other@example.test")
    @order_ids = [ @order.id, @other.id ]
  end

  teardown do
    PromotionReservation.where(order_id: @order_ids).delete_all
    PromotionCodeRedemption.where(order_id: @order_ids).delete_all
    Order.where(id: @order_ids).delete_all
    @promotion.destroy!
  end

  test "two real PostgreSQL connections compete for the last global use without deadlock" do
    first, second = contend(first: -> { reserve }, second: -> { reserve(@other) })
    assert first.held?
    assert_equal :quota_reached, second
    assert_equal 1, @promotion.reservations.blocking.count
  end

  test "simultaneous replays of the same order return one reservation" do
    first, second = contend(first: -> { reserve }, second: -> { reserve })
    assert_equal first.id, second.id
    assert_equal 1, @promotion.reservations.count
  end

  test "same normalized email serializes even without a global quota" do
    @promotion.update!(max_uses: nil, once_per_customer: true)
    @order.destroy!
    @other.destroy!
    @order = reservation_order(email: " Guest@EXAMPLE.test ")
    @other = reservation_order(email: "guest@example.test")
    @order_ids = [ @order.id, @other.id ]
    first, second = contend(first: -> { reserve }, second: -> { reserve(@other) })
    assert first.held?
    assert_equal :already_used, second
  end

  test "different emails can both reserve when global capacity remains" do
    @promotion.update!(max_uses: nil, once_per_customer: true)
    @order.destroy!
    @other.destroy!
    @order = reservation_order
    @other = reservation_order(email: "other@example.test")
    @order_ids = [ @order.id, @other.id ]
    first, second = contend(first: -> { reserve }, second: -> { reserve(@other) })
    assert first.held?
    assert second.held?
    assert_equal 2, @promotion.reservations.blocking.count
  end

  test "rollback of the first holder allows the waiting request to reserve" do
    _first, second = contend(first: -> { reserve }, second: -> { reserve(@other) }, rollback: true)
    assert second.held?
    assert_equal [ @other.id ], @promotion.reservations.pluck(:order_id)
  end

  test "repeated simulated paid callbacks confirm one ledger entry atomically" do
    reserve
    first, second = contend(first: -> { record_test_payment }, second: -> { record_test_payment })
    assert first.confirmed?
    assert_equal first.id, second.id
    assert_equal 1, @promotion.redemptions.count
    assert_equal 0, @promotion.reservations.blocking.count
  end

  test "confirmation concurrent with a new reservation never makes capacity disappear" do
    reserve
    _first, second = contend(first: -> { record_test_payment }, second: -> { reserve(@other) })
    assert_equal :quota_reached, second
    assert_equal 1, @promotion.redemptions.count
    assert_equal 0, @promotion.reservations.blocking.count
  end

  test "secure release lets a waiting order use the freed capacity" do
    reserve
    release = -> do
      Order.find(@order.id).update!(status: :cancelled)
      @service.release!(order_id: @order.id, proof: no_checkout_proof, reason: "verified without checkout")
    end
    first, second = contend(first: release, second: -> { reserve(@other) })
    assert first.released?
    assert second.held?
    assert_equal [ @other.id ], @promotion.reservations.blocking.pluck(:order_id)
  end

  test "release and payment confirmation cannot both succeed on the same order" do
    reserve
    confirmation = -> do
      Order.find(@order.id).update!(status: :paid, paid_at: Time.current)
      @service.confirm!(order_id: @order.id)
    end
    release = -> { @service.release!(order_id: @order.id, proof: no_checkout_proof, reason: "cancellation raced") }
    first, second = contend(first: confirmation, second: release)
    assert first.confirmed?
    assert_equal :confirmed_reservation, second
    assert @order.reload.paid?
  end

  test "administrative deactivation serializes with reservation and does not revoke existing holds" do
    reserve
    first = -> { PromotionCode.lock.find(@promotion.id).update!(active: false) }
    _result, second = contend(first: first, second: -> { reserve(@other) })
    assert_equal :inactive_code, second
    assert reserve.held?
    assert record_test_payment.confirmed?
  end

  test "quota modification under its row lock makes the waiting old contract invalid" do
    first = -> { PromotionCode.lock.find(@promotion.id).update!(max_uses: 2) }
    _result, second = contend(first: first, second: -> { reserve(@other) })
    assert_equal :conditions_changed, second
    assert_equal 0, @promotion.reservations.count
  end

  test "reliable read waits for an in-flight transition and returns the committed state" do
    reserve
    first = -> { @service.review!(order_id: @order.id, reason: "unknown payment") }
    _result, second = contend(first: first, second: -> { @service.read(order_id: @order.id) })
    assert second.review?
    assert second.readonly?
  end

  private

  # Force a genuine overlap, observe PostgreSQL's wait graph, then let the first
  # transaction finish. No mocks, scheduler sleeps or timing-based success checks.
  def contend(first:, second:, rollback: false)
    entered = Queue.new
    release = Queue.new
    pids = Queue.new
    workers = []
    workers << Thread.new do
      Order.connection_pool.with_connection do |connection|
        connection.execute("SET statement_timeout = '8s'")
        connection.transaction do
          result = first.call
          entered << connection.select_value("SELECT pg_backend_pid()")
          release.pop
          raise ActiveRecord::Rollback if rollback
          result
        end
      ensure
        connection.execute("RESET statement_timeout")
      end
    end
    first_pid = Timeout.timeout(5) { entered.pop }
    workers << Thread.new do
      Order.connection_pool.with_connection do |connection|
        connection.execute("SET statement_timeout = '8s'")
        pids << connection.select_value("SELECT pg_backend_pid()")
        begin
          second.call
        rescue PromotionReservations::Invalid => error
          error.code
        end
      ensure
        connection.execute("RESET statement_timeout")
      end
    end
    second_pid = Timeout.timeout(5) { pids.pop }
    assert_not_equal first_pid, second_pid
    assert_not_equal first_pid, Order.connection.select_value("SELECT pg_backend_pid()")
    Order.uncached do
      Timeout.timeout(5) do
        loop do
          break if Order.connection.select_value("SELECT #{first_pid.to_i} = ANY(pg_blocking_pids(#{second_pid.to_i}))")
          Thread.pass
        end
      end
    end
    release << true
    workers.map { |worker| Timeout.timeout(10) { worker.value } }
  ensure
    release << true
    workers&.each { |worker| worker.join(10) }
  end
end
