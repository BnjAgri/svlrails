class ProcessStripeWebhook
  class InvalidEvent < StandardError; end

  PAYMENT_EVENTS = %w[checkout.session.completed checkout.session.async_payment_succeeded].freeze

  def initialize(event)
    @event = event
  end

  def call
    unless @event.is_a?(Hash) && @event["type"].is_a?(String)
      raise InvalidEvent, "Invalid event envelope"
    end
    return unless PAYMENT_EVENTS.include?(@event["type"])

    data = @event["data"]
    checkout = data["object"] if data.is_a?(Hash)
    unless checkout.is_a?(Hash) && checkout["object"] == "checkout.session"
      raise InvalidEvent, "Invalid Checkout Session"
    end
    # Completion alone is not proof of payment for delayed payment methods.
    return unless checkout["payment_status"] == "paid"

    metadata = checkout["metadata"]
    order_id = metadata["order_id"] if metadata.is_a?(Hash)
    unless order_id.is_a?(String) && order_id.match?(/\A[1-9]\d*\z/)
      raise InvalidEvent, "Missing or invalid order ID"
    end

    order = Order.find(order_id)
    order.with_lock do
      unless checkout["mode"] == "payment" && checkout["id"].is_a?(String) &&
          checkout["id"].present? && checkout["id"] == order.stripe_checkout_session_id &&
          checkout["currency"] == "eur" && checkout["amount_total"].is_a?(Integer) &&
          checkout["amount_total"] == order.total_cents
        raise InvalidEvent, "Checkout Session does not match the order"
      end

      # The row lock makes this guard atomic even when Stripe delivers concurrently.
      # Do not regress fulfilled orders or reopen cancelled orders.
      return unless order.pending?

      intent = checkout["payment_intent"]
      intent = intent["id"] if intent.is_a?(Hash)
      unless intent.nil? || (intent.is_a?(String) && intent.present?)
        raise InvalidEvent, "Invalid payment intent"
      end
      attributes = { status: :paid, paid_at: Time.current }
      attributes[:stripe_payment_intent_id] = intent if intent.present?
      order.update!(attributes)
    end
  end
end
