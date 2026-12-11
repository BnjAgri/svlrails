require "test_helper"
require "timeout"
require_relative "../support/stripe_checkout_preparation_helpers"

class StripeCheckoutPreparationConcurrencyTest < ActiveSupport::TestCase
  include StripeCheckoutPreparationHelpers
  self.use_transactional_tests = false

  setup do
    @order = commercial_order
    @sessions = RecordingSessions.new
    @sessions.on_retrieve = ->(id, *) { remote_session(id: id) }
    @client = fake_client(@sessions)
  end

  teardown { clean_stripe_preparation_data }

  test "simultaneous requests use distinct PostgreSQL connections and cannot issue two sessions" do
    blocked_creation do |worker|
      assert_raises(StripeOrderLock::Busy) { stripe_service(Order.find(@order.id)).call }
      assert_raises(StripeOrderLock::Busy) { stripe_service(Order.find(@order.id)).prepare! }
      finish_creation(worker)
      assert_kind_of Stripe::StripeObject, worker.value
    end
    assert_equal 1, @sessions.creates.size
    assert_equal 1, @order.stripe_checkout_attempts.count
    assert stripe_service.call
    assert_equal 1, @sessions.creates.size
  end

  test "the existing cancellation lock conflicts with the preparatory adapter during network" do
    blocked_creation do |worker|
      assert_raises(OrderWorkflow::InvalidTransition) { OrderWorkflow.new(Order.find(@order.id)).cancel! }
      finish_creation(worker)
    end
    assert @order.reload.pending?
    assert_equal 1, @order.stripe_checkout_attempts.count
  end

  test "row locks remain available to a simulated payment transition while network is pending" do
    blocked_creation do |worker|
      Timeout.timeout(5) do
        Order.transaction { Order.lock.find(@order.id).update!(status: :paid, paid_at: Time.current) }
      end
      finish_creation(worker)
      assert_kind_of StripeCheckoutRequest::Invalid, worker.value
      assert_equal :order_changed_during_network, worker.value.code
    end
    attempt = @order.stripe_checkout_attempts.sole
    assert attempt.review?
    assert attempt.stripe_session_id.present?, "A valid returned session must be retained for reconciliation"
    assert @order.reload.paid?
    assert_equal 1, @sessions.creates.size
  end

  test "timeout after an overlapping request preserves one key and one generation on recovery" do
    blocked_creation(fail_after_network: true) do |worker|
      assert_raises(StripeOrderLock::Busy) { stripe_service(Order.find(@order.id)).call }
      finish_creation(worker)
      assert_equal :network_uncertain, worker.value.code
    end
    first = @order.stripe_checkout_attempts.sole
    assert first.creating?
    @sessions.on_create = ->(*) { remote_session }
    assert stripe_service.call
    assert_equal @sessions.creates.first, @sessions.creates.last
    assert_equal 1, @order.stripe_checkout_attempts.count
  end

  test "generation replacement holds the advisory lock while remotely proving nonpayability" do
    @sessions.on_create = ->(*) { remote_session }
    stripe_service.call
    previous = @order.stripe_checkout_attempts.sole
    entered = Queue.new
    release = Queue.new
    @sessions.on_retrieve = lambda do |id, *|
      entered << Order.connection.select_value("SELECT pg_backend_pid()")
      release.pop
      remote_session(previous, id: id, status: "expired")
    end
    worker = Thread.new do
      Order.connection_pool.with_connection { stripe_service(Order.find(@order.id)).call }
    end
    first_pid = Timeout.timeout(5) { entered.pop }
    assert_not_equal first_pid, Order.connection.select_value("SELECT pg_backend_pid()")
    assert_raises(StripeOrderLock::Busy) { stripe_service(Order.find(@order.id)).call }
    release << true
    assert worker.join(5)
    assert worker.value
    assert previous.reload.nonpayable?
    assert_equal 2, @sessions.creates.size
    assert_equal 2, @order.stripe_checkout_attempts.count
    assert_equal 1, @order.stripe_checkout_attempts.where.not(status: :nonpayable).count
  ensure
    release << true
    worker&.join(5)
  end

  test "SQL unique index serializes conflicting inserts on independent PostgreSQL connections" do
    attributes = StripeCheckoutRequest.build(order: @order, generation: 1, settings: stripe_settings)
      .merge(order_id: @order.id, generation: 1, idempotency_key: "sql-race-#{@order.id}")
    entered = Queue.new
    release = Queue.new
    second_ready = Queue.new
    workers = []
    workers << Thread.new do
      Order.connection_pool.with_connection do |connection|
        connection.transaction do
          StripeCheckoutAttempt.new(attributes).save!(validate: false)
          entered << connection.select_value("SELECT pg_backend_pid()")
          release.pop
        end
      end
    end
    first_pid = Timeout.timeout(5) { entered.pop }
    workers << Thread.new do
      Order.connection_pool.with_connection do |connection|
        connection.execute("SET statement_timeout = '8s'")
        second_ready << connection.select_value("SELECT pg_backend_pid()")
        begin
          StripeCheckoutAttempt.new(attributes).save!(validate: false)
        rescue ActiveRecord::RecordNotUnique => error
          error
        ensure
          connection.execute("RESET statement_timeout")
        end
      end
    end
    second_pid = Timeout.timeout(5) { second_ready.pop }
    assert_not_equal first_pid, second_pid
    Order.uncached do
      Timeout.timeout(5) do
        loop do
          break if Order.connection.select_value("SELECT #{first_pid.to_i} = ANY(pg_blocking_pids(#{second_pid.to_i}))")
          Thread.pass
        end
      end
    end
    release << true
    workers.each { |worker| assert worker.join(10), "SQL race must finish without deadlock" }
    assert_kind_of ActiveRecord::RecordNotUnique, workers.last.value
    assert_equal 1, @order.stripe_checkout_attempts.count
  ensure
    release << true
    workers&.each { |worker| worker.join(10) }
  end

  private

  def blocked_creation(fail_after_network: false)
    entered = Queue.new
    @release = Queue.new
    @sessions.on_create = lambda do |*|
      entered << [ Order.connection.select_value("SELECT pg_backend_pid()"), Order.connection.transaction_open? ]
      @release.pop
      raise Stripe::APIConnectionError, "synthetic timeout" if fail_after_network
      remote_session
    end
    worker = Thread.new do
      Order.connection_pool.with_connection { stripe_service(Order.find(@order.id)).call }
    rescue StripeCheckoutRequest::Invalid => error
      error
    end
    pid, in_transaction = Timeout.timeout(5) { entered.pop }
    assert_not_equal pid, Order.connection.select_value("SELECT pg_backend_pid()")
    assert_equal false, in_transaction
    assert @order.stripe_checkout_attempts.sole.creating?
    yield worker
  ensure
    @release << true
    worker&.join(5)
  end

  def finish_creation(worker)
    @release << true
    assert worker.join(5), "Network simulation must finish"
  end
end
