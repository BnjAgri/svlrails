class CreateStripeCheckoutSession
  class Unavailable < StandardError; end

  def initialize(order:, success_url:, cancel_url:)
    @order = order
    @success_url = success_url
    @cancel_url = cancel_url
  end

  def call
    @order.with_lock do
      raise Unavailable, "Only pending orders can be paid." unless @order.pending?

      secret_key = Rails.application.config.x.stripe.secret_key
      raise Unavailable, "Payment is not configured yet. Please try again later." if secret_key.blank?

      sessions = Stripe::StripeClient.new(secret_key).v1.checkout.sessions
      previous_id = @order.stripe_checkout_session_id
      if previous_id.present?
        existing = sessions.retrieve(previous_id)
        return existing if existing.status == "open"
        unless existing.status == "expired"
          raise Unavailable, "This payment session has already completed. Payment confirmation is pending."
        end
      end

      items = @order.order_items.includes(:product).order(:id).to_a
      subtotal = items.sum { |item| item.unit_price_cents * item.quantity }
      unless items.any? && @order.shipping_cents.zero? && @order.discount_cents.zero? &&
          subtotal == @order.subtotal_cents && subtotal == @order.total_cents
        raise Unavailable, "The order totals cannot be submitted for payment."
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
      @order.update!(stripe_checkout_session_id: checkout.id)
      checkout
    end
  end
end
