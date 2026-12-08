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
    raise Unavailable, "Stripe n’est pas configuré. L’annulation reste à confirmer." if secret.blank?

    client = Stripe::StripeClient.new(secret)
    sessions = client.v1.checkout.sessions
    checkout = sessions.retrieve(@order.stripe_checkout_session_id)
    unless checkout.id == @order.stripe_checkout_session_id
      raise Unavailable, "Impossible de vérifier la session Stripe. L’annulation est refusée."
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
      raise Unavailable, "Le paiement est finalisé, en cours ou non vérifié. Vérifiez son état dans Stripe avant d’annuler."
    end

    # An expired Checkout alone is insufficient if an associated payment can settle.
    intent = checkout.payment_intent
    if intent.present?
      intent = client.v1.payment_intents.retrieve(intent.is_a?(String) ? intent : intent.id)
      unless intent.status == "canceled"
        raise Unavailable, "Un paiement peut encore aboutir. Vérifiez son état dans Stripe avant d’annuler."
      end
    end
  rescue CommercialCheckoutAccess::Closed => error
    raise Unavailable, error.message
  rescue Stripe::StripeError
    raise Unavailable, "Stripe n’a pas pu vérifier l’annulation. La commande reste active. Réessayez."
  end
end
