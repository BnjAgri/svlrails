# Serialize Checkout creation and cancellation without holding a SQL transaction
# across network calls. A crashed connection releases its PostgreSQL session lock.
class StripeOrderLock
  class Busy < StandardError; end

  def self.synchronize(order)
    Order.connection_pool.with_connection do |connection|
      key = "hashtextextended(#{connection.quote("stripe-order-#{order.id}")}, 0)"
      # These SELECTs change the PostgreSQL session state and must execute every time.
      acquired = Order.uncached { connection.select_value("SELECT pg_try_advisory_lock(#{key})") }
      raise Busy, "Une opération de paiement est en cours. Réessayez." unless acquired

      begin
        yield
      ensure
        Order.uncached { connection.select_value("SELECT pg_advisory_unlock(#{key})") }
      end
    end
  end
end
