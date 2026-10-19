class CreateStripeCheckoutSession
  class Unavailable < StandardError; end

  def initialize(order:, success_url:, cancel_url:)
    @order = order
    @success_url = success_url
    @cancel_url = cancel_url
  end

  def call
    CommercialCheckoutAccess.historical!(@order)
    StripeOrderLock.synchronize(@order) do
      @order.reload
      CommercialCheckoutAccess.historical!(@order)
      raise Unavailable, "Only pending orders can be paid." unless @order.pending?
      if @order.stripe_checkout_creation_pending? &&
          (@order.stripe_checkout_creation_started_at.nil? || @order.stripe_checkout_creation_started_at < 23.hours.ago)
        raise Unavailable, "Checkout creation is too old to retry safely. Reconcile with Stripe before any new payment."
      end

      secret_key = Rails.application.config.x.stripe.secret_key
      raise Unavailable, "Payment is not configured yet. Please try again later." if secret_key.blank?

      sessions = Stripe::StripeClient.new(secret_key).v1.checkout.sessions
      previous_id = @order.stripe_checkout_session_id
      if previous_id.present?
        existing = sessions.retrieve(previous_id)
        return existing if existing.status == "open" && existing.payment_status == "unpaid"
        unless existing.status == "expired"
          raise Unavailable, "This payment session has already completed. Payment confirmation is pending."
        end
        # Do not replace a session whose payment outcome is still ambiguous.
        ExpireOrderCheckout.new(@order).call
      end

      items = @order.order_items.includes(:product).order(:id).to_a
      subtotal = items.sum { |item| item.unit_price_cents * item.quantity }
      unless items.any? && @order.shipping_cents.zero? && @order.discount_cents.zero? &&
          subtotal == @order.subtotal_cents && subtotal == @order.total_cents
        raise Unavailable, "The order totals cannot be submitted for payment."
      end

      @order.with_lock do
        raise Unavailable, "Payment state changed. Please review the order." unless @order.pending?
        @order.update!(stripe_checkout_creation_pending: true,
          stripe_checkout_creation_started_at: @order.stripe_checkout_creation_started_at || Time.current)
      end
      checkout = sessions.create({
        mode: "payment",
        customer_email: @order.customer_email,
        client_reference_id: @order.id.to_s,
        metadata: { order_id: @order.id.to_s },
        payment_intent_data: { metadata: { order_id: @order.id.to_s } },
        line_items: items.map { |item|
          { quantity: item.quantity, price_data: {
            currency: "eur", unit_amount: item.unit_price_cents,
            product_data: { name: item.product.name }
          } }
        },
        success_url: @success_url,
        cancel_url: @cancel_url
      }, { idempotency_key: "order-#{@order.id}-checkout-#{previous_id.presence || 'initial'}" })
      @order.with_lock do
        unless @order.pending? && @order.stripe_checkout_session_id == previous_id
          raise Unavailable, "Payment state changed while creating Checkout. Reconcile with Stripe before retrying."
        end
        @order.update!(stripe_checkout_session_id: checkout.id, stripe_checkout_creation_pending: false,
          stripe_checkout_creation_started_at: nil)
      end
      checkout
    end
  rescue CommercialCheckoutAccess::Closed, StripeOrderLock::Busy, ExpireOrderCheckout::Unavailable => error
    raise Unavailable, error.message
  end
end
