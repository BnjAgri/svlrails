# Serialize Checkout creation and cancellation without holding a SQL transaction
# across network calls. A crashed connection releases its PostgreSQL session lock.
class StripeOrderLock
  class Busy < StandardError; end

  def self.synchronize(order)
    Order.connection_pool.with_connection do |connection|
      key = "hashtextextended(#{connection.quote("stripe-order-#{order.id}")}, 0)"
      acquired = connection.select_value("SELECT pg_try_advisory_lock(#{key})")
      raise Busy, "A payment operation is in progress. Please try again." unless acquired

      begin
        yield
      ensure
        connection.select_value("SELECT pg_advisory_unlock(#{key})")
      end
    end
  end
end
