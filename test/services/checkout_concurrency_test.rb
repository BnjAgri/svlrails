require "test_helper"
require "timeout"

class CheckoutConcurrencyTest < ActiveSupport::TestCase
  include Rails.application.routes.url_helpers
  self.use_transactional_tests = false

  setup do
    @product = Product.create!(name: "Concurrent checkout", slug: "checkout-#{SecureRandom.hex(8)}", price_cents: 1250)
    @details = { email: "checkout-#{SecureRandom.hex(8)}@example.test", first_name: "Test", last_name: "Customer",
      address: "Test address", postcode: "75001", city: "Paris" }
    browser = ActionDispatch::Integration::Session.new(Rails.application)
    browser.post cart_items_path, params: { product_id: @product.id, quantity: 2 }
    browser.get new_checkout_path
    token = Nokogiri::HTML(browser.response.body).at_css("input[name='checkout[attempt_token]']")["value"]
    @attempt = CheckoutAttempt.find_by!(token: token)
    @cookie_key = Rails.application.config.session_options.fetch(:key)
    @cookie = browser.cookies[@cookie_key]
    @previous_adapter = OrderMailDeliveryJob.queue_adapter
    OrderMailDeliveryJob.queue_adapter = :solid_queue
    @previous_job_ids = SolidQueue::Job.pluck(:id)
  end

  teardown do
    OrderMailDeliveryJob.queue_adapter = @previous_adapter if @previous_adapter
    SolidQueue::Job.where.not(id: @previous_job_ids).delete_all if @previous_job_ids
    if @details
      orders = Order.where(customer_email: @details[:email])
      CheckoutAttempt.where(order_id: orders.select(:id)).delete_all
      orders.destroy_all
    end
    CheckoutAttempt.where(id: @attempt.id).delete_all if @attempt
    @product&.destroy!
  end

  test "two concurrent HTTP requests with the same key create one order and one job pair" do
    assert_single_result([ @attempt.token, @attempt.token ])
  end

  test "two concurrent HTTP requests with distinct keys cannot split one server cart attempt" do
    assert_single_result([ SecureRandom.hex(32), SecureRandom.hex(32) ])
  end

  test "a waiting request succeeds after the first transaction and its first mail job roll back" do
    entered = Queue.new
    release = Queue.new
    second_ready = Queue.new
    workers = []
    calls = 0
    mutex = Mutex.new
    original_mailer = OrderMailer.method(:new_order)
    mailer = lambda do |order|
      first = mutex.synchronize { calls += 1; calls == 1 }
      if first
        entered << Order.connection_pool.with_connection { |connection| connection.select_value("SELECT pg_backend_pid()") }
        release.pop
        raise "Simulated queue insertion failure"
      end
      original_mailer.call(order)
    end

    assert_difference [ "Order.count", "OrderItem.count" ], 1 do
      assert_difference "SolidQueue::Job.count", 2 do
        OrderMailer.stub(:new_order, mailer) do
          begin
            workers << Thread.new do
              post_checkout(@attempt.token)
            rescue RuntimeError => error
              error
            end
            first_pid = Timeout.timeout(5) { entered.pop }
            workers << Thread.new do
              Order.connection_pool.with_connection do |connection|
                second_ready << connection.select_value("SELECT pg_backend_pid()")
                post_checkout(SecureRandom.hex(32))
              end
            end
            second_pid = Timeout.timeout(5) { second_ready.pop }
            assert_not_equal first_pid, second_pid
            wait_for_locks([ second_pid ])
          ensure
            release << true
            workers.each { |worker| worker.join(5) }
          end
          assert_kind_of RuntimeError, workers.first.value
          assert_equal 303, workers.last.value.response.status
        end
      end
    end
    assert_equal 1, @attempt.reload.order.order_items.count
  end

  private

  def post_checkout(token)
    browser = ActionDispatch::Integration::Session.new(Rails.application)
    browser.cookies[@cookie_key] = @cookie
    browser.post checkout_path, params: { checkout: @details.merge(attempt_token: token) }, headers: { "Idempotency-Key" => token }
    browser
  end

  def assert_single_result(tokens)
    ready = Queue.new
    start = Queue.new
    workers = []
    assert_difference [ "Order.count", "OrderItem.count" ], 1 do
      assert_difference "SolidQueue::Job.count", 2 do
        begin
          @attempt.with_lock do
            workers = tokens.map do |token|
              Thread.new do
                Order.connection_pool.with_connection do |connection|
                  ready << connection.select_value("SELECT pg_backend_pid()")
                  start.pop
                  post_checkout(token)
                end
              end
            end
            pids = 2.times.map { Timeout.timeout(5) { ready.pop } }
            assert_equal 2, pids.uniq.size
            2.times { start << true }
            wait_for_locks(pids)
          end
        ensure
          2.times { start << true }
          workers.each { |worker| worker.join(5) }
        end
        responses = workers.map { |worker| Timeout.timeout(5) { worker.value } }
        assert_equal [ 303, 303 ], responses.map { |browser| browser.response.status }
        assert_equal 1, responses.map { |browser| browser.response.location }.uniq.size
      end
    end
    order = @attempt.reload.order
    assert_equal 2500, order.total_cents
    assert_equal 1, order.order_items.count
    assert_equal 1, CheckoutAttempt.where(token: @attempt.token).count
  end

  def wait_for_locks(pids)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
    Order.connection_pool.with_connection do |connection|
      loop do
        connection.execute("SELECT pg_stat_clear_snapshot()")
        count = connection.select_value("SELECT count(*) FROM pg_stat_activity WHERE pid IN (#{pids.map(&:to_i).join(',')}) AND wait_event_type = 'Lock'").to_i
        return if count == pids.size
        raise "Concurrent checkout requests did not wait on PostgreSQL locks" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        sleep 0.01
      end
    end
  end
end
