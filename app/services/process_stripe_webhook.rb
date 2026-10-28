class ProcessStripeWebhook
  class InvalidEvent < StandardError; end

  PAYMENT_EVENTS = %w[checkout.session.completed checkout.session.async_payment_succeeded].freeze

  def initialize(event)
    @event = event
    @commercial_test = false
  end

  if Rails.env.test?
    # The HTTP controller never selects this interface. Signature verification is
    # still required at the transport boundary; tests inject authenticated events.
    def self.for_test(event)
      CommercialCheckoutAccess.test_only!
      new(event).tap { |handler| handler.instance_variable_set(:@commercial_test, true) }
    end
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
      if order.commercial_version.present?
        sandbox = commercial_access(order)
        return CommercialCheckoutPayment.new(order: order, event: @event, checkout: checkout, sandbox: sandbox).call
      end
      unless checkout["mode"] == "payment" && checkout["id"].is_a?(String) &&
          checkout["id"].present? && checkout["id"] == order.stripe_checkout_session_id &&
          checkout["currency"] == "eur" && checkout["amount_total"].is_a?(Integer) &&
          checkout["amount_total"] == order.total_cents
        raise InvalidEvent, "Checkout Session does not match the order"
      end

      intent = checkout["payment_intent"]
      intent = intent["id"] if intent.is_a?(Hash)
      unless intent.nil? || (intent.is_a?(String) && intent.present?)
        raise InvalidEvent, "Invalid payment intent"
      end
      if order.cancelled?
        record_incident!(order, checkout, intent)
        return
      end
      # Never regress fulfilled orders. The row lock also deduplicates notifications.
      return unless order.pending?

      OrderWorkflow.new(order).mark_paid!(payment_intent_id: intent)
    end
  end

  private

  def commercial_access(order)
    return if @commercial_test && Rails.env.test?
    if order.stripe_sandbox_run
      StripeSandboxAccess.for_order(order)
    else
      CommercialCheckoutAccess.live_order!(order, require_generation: true)
      nil
    end
  rescue CommercialCheckoutAccess::Closed
    raise InvalidEvent, "Commercial checkout is closed"
  end

  def record_incident!(order, checkout, intent)
    event_id = @event["id"]
    raise InvalidEvent, "Missing event ID" unless event_id.is_a?(String) && event_id.present?
    return if order.stripe_payment_incidents.exists?(stripe_event_id: event_id)

    first_alert = !order.stripe_payment_incidents.exists?(checkout_session_id: checkout["id"])
    incident = order.stripe_payment_incidents.create!(
      stripe_event_id: event_id, event_type: @event["type"],
      checkout_session_id: checkout["id"], payment_intent_id: intent,
      amount_cents: checkout["amount_total"], currency: checkout["currency"]
    )
    OrderMailer.payment_review_required(incident).deliver_later if first_alert
  end
end
