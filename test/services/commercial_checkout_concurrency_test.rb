require "test_helper"
require "minitest/mock"
require "timeout"
require_relative "../support/commercial_checkout_helpers"

class CommercialCheckoutConcurrencyTest < ActiveSupport::TestCase
  include CommercialCheckoutHelpers
  self.use_transactional_tests = false

  setup { setup_commercial_checkout }
  teardown { cleanup_commercial_checkout }

  test "two integrated orders contend for the last promotion use through PostgreSQL" do
    first, second = creation_race
    assert_kind_of Order, first
    assert_kind_of CalculateCommercialCheckout::Invalid, second
    assert_equal :quota_reached, second.code
    assert_equal 1, @promotion.reservations.count
    assert_equal 1, CheckoutAttempt.where(token: @browser_sessions.map { |session| session[:checkout_cart_token] }).where.not(order_id: nil).count
    assert_empty SolidQueue::Job.where.not(id: @initial_jobs)
  end

  test "same checkout attempt replay waits and returns the one committed order" do
    first, second = creation_race(same_attempt: true)
    assert_kind_of Order, first
    assert_equal first.id, second.id
    assert_equal 1, @promotion.reservations.count
    assert_empty SolidQueue::Job.where.not(id: @initial_jobs)
  end

  test "rollback of first integrated transaction leaves capacity for its waiting competitor" do
    first, second = creation_race(rollback: true)
    assert_kind_of RuntimeError, first
    assert_kind_of Order, second
    assert_equal second.id, @promotion.reservations.sole.order_id
    assert_empty SolidQueue::Job.where.not(id: @initial_jobs)
    assert_nil CheckoutAttempt.find_by!(token: @browser[:checkout_cart_token]).order_id
  end

  test "authenticated payment can win while cancellation is checking Stripe without SQL locks" do
    @order = quote_and_create(promotion: true)
    checkout.pay!
    entered = Queue.new
    release = Queue.new
    @sessions.on_retrieve = lambda do |*|
      entered << [ Order.connection.select_value("SELECT pg_backend_pid()"), Order.connection.transaction_open? ]
      release.pop
      remote_session(status: "expired")
    end
    worker = Thread.new do
      Order.connection_pool.with_connection { checkout.cancel! }
    rescue CommercialCheckoutCancellation::Uncertain => error
      error
    end
    pid, transaction = Timeout.timeout(5) { entered.pop }
    assert_not_equal pid, Order.connection.select_value("SELECT pg_backend_pid()")
    assert_equal false, transaction
    Timeout.timeout(5) { webhook }
    release << true
    assert worker.join(5)
    assert_kind_of CommercialCheckoutCancellation::Uncertain, worker.value
    assert @order.reload.paid?
    assert @order.promotion_reservation.reload.confirmed?
    assert_equal 1, @promotion.redemptions.count
    assert_equal 2, SolidQueue::Job.where.not(id: @initial_jobs).count
  ensure
    release << true
    worker&.join(5)
  end

  test "webhook on an independent PostgreSQL connection precedes create response without a second generation" do
    @order = quote_and_create(promotion: true)
    entered = Queue.new
    release = Queue.new
    @sessions.on_create = lambda do |*|
      entered << [ Order.connection.select_value("SELECT pg_backend_pid()"), Order.connection.transaction_open? ]
      release.pop
      remote_session
    end
    worker = Thread.new do
      Order.connection_pool.with_connection { checkout.pay! }
    rescue StripeCheckoutRequest::Invalid => error
      error
    end
    pid, transaction = Timeout.timeout(5) { entered.pop }
    assert_not_equal pid, Order.connection.select_value("SELECT pg_backend_pid()")
    assert_equal false, transaction
    assert_nil @order.stripe_checkout_attempts.sole.stripe_session_id
    Timeout.timeout(5) { webhook }
    release << true
    assert worker.join(5)
    assert_equal :order_changed_during_network, worker.value.code
    assert @order.reload.paid?
    assert @order.promotion_reservation.reload.confirmed?
    assert_equal 1, @order.stripe_checkout_attempts.count
    assert_equal 2, SolidQueue::Job.where.not(id: @initial_jobs).count
  ensure
    release << true
    worker&.join(5)
  end

  private

  def creation_race(same_attempt: false, rollback: false)
    other = same_attempt ? @browser : new_browser
    first_service = checkout
    second_service = same_attempt ? checkout : checkout(other, email: "other@example.test")
    first_token = token
    second_token = same_attempt ? first_token : token(other)
    first_quote = first_service.quote!(request: @request, token: first_token, promotion_code: @promotion.code)
    second_quote = same_attempt ? first_quote : second_service.quote!(request: @request, token: second_token, promotion_code: @promotion.code)
    entered, release, second_ready = Queue.new, Queue.new, Queue.new
    original = StripeCheckoutRequest.method(:build)
    workers = []
    hold_first_order = lambda do |order:, **settings|
      request = original.call(order: order, **settings)
      if order.customer_email == "guest@example.test"
        entered << Order.connection.select_value("SELECT pg_backend_pid()")
        release.pop
        raise "Synthetic rollback" if rollback
      end
      request
    end
    StripeCheckoutRequest.stub(:build, hold_first_order) do
      workers << creation_worker(first_service, first_quote, first_token)
      first_pid = Timeout.timeout(5) { entered.pop }
      workers << creation_worker(second_service, second_quote, second_token, ready: second_ready)
      second_pid = Timeout.timeout(5) { second_ready.pop }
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
    end
  ensure
    release << true
    workers.each { |worker| worker.join(10) }
  end

  def creation_worker(service, quote, selection, ready: nil)
    Thread.new do
      Order.connection_pool.with_connection do |connection|
        connection.execute("SET statement_timeout = '8s'")
        ready << connection.select_value("SELECT pg_backend_pid()") if ready
        service.create!(quote_digest: quote.quote_digest, request: @request, token: selection, promotion_code: @promotion.code)
      ensure
        connection.execute("RESET statement_timeout")
      end
    rescue CommercialCheckout::Invalid, CalculateCommercialCheckout::Invalid, RuntimeError => error
      error
    end
  end
end
