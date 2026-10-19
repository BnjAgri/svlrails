class ExpireOrderCheckout
  class Unavailable < StandardError; end

  def initialize(order)
    @order = order
  end

  # Caller holds StripeOrderLock, but no database row lock or SQL transaction.
  def call
    CommercialCheckoutAccess.historical!(@order.reload)
    return if @order.stripe_checkout_session_id.blank?

    secret = Rails.application.config.x.stripe.secret_key
    raise Unavailable, "Stripe is not configured; cancellation has not been confirmed." if secret.blank?

    client = Stripe::StripeClient.new(secret)
    sessions = client.v1.checkout.sessions
    checkout = sessions.retrieve(@order.stripe_checkout_session_id)
    unless checkout.id == @order.stripe_checkout_session_id
      raise Unavailable, "Stripe session could not be verified. Cancellation refused."
    end
    if checkout.status == "open" && checkout.payment_status == "unpaid"
      begin
        sessions.expire(checkout.id)
      rescue Stripe::InvalidRequestError
        # Payment or another expiry can win the race. Only a fresh read decides.
      end
      checkout = sessions.retrieve(@order.stripe_checkout_session_id)
    end

    unless checkout.id == @order.stripe_checkout_session_id &&
        checkout.status == "expired" && checkout.payment_status == "unpaid"
      raise Unavailable, "Payment is completed, in progress or unverified. Cancellation refused; reconcile with Stripe."
    end

    # An expired Checkout alone is insufficient if an associated payment can settle.
    intent = checkout.payment_intent
    if intent.present?
      intent = client.v1.payment_intents.retrieve(intent.is_a?(String) ? intent : intent.id)
      unless intent.status == "canceled"
        raise Unavailable, "A payment may still settle. Cancellation refused; reconcile with Stripe."
      end
    end
  rescue CommercialCheckoutAccess::Closed => error
    raise Unavailable, error.message
  rescue Stripe::StripeError
    raise Unavailable, "Stripe could not verify cancellation. The order has not been cancelled; please retry."
  end
end
