class OrderWorkflow
  class InvalidTransition < StandardError; end

  def initialize(order)
    @order = order
  end

  # Call only after server-side payment verification (currently ProcessStripeWebhook).
  def mark_paid!(payment_intent_id: nil)
    CommercialCheckoutAccess.historical!(@order)
    @order.with_lock do
      CommercialCheckoutAccess.historical!(@order)
      return false unless @order.pending?

      attributes = { status: :paid, paid_at: Time.current }
      attributes[:stripe_payment_intent_id] = payment_intent_id if payment_intent_id.present?
      @order.update!(attributes)
      OrderMailer.order_paid(@order).deliver_later
      OrderMailer.admin_order_paid(@order).deliver_later
      true
    end
  end

  def mark_sent!
    transition!(:sent, from: %w[paid], timestamp: :sent_at)
  end

  def mark_done!
    transition!(:done, from: %w[sent], timestamp: :completed_at)
  end

  def cancel!
    StripeOrderLock.synchronize(@order) do
      @order.reload
      CommercialCheckoutAccess.historical!(@order)
      return false if @order.cancelled?
      unless @order.pending?
        raise InvalidTransition, "Cannot change #{@order.status} order to cancelled"
      end
      if @order.stripe_checkout_creation_pending?
        raise InvalidTransition, "A Checkout creation has an unknown outcome. Recover it before cancelling."
      end
      if @order.stripe_payment_intent_id.present?
        raise InvalidTransition, "An existing payment requires reconciliation before cancellation."
      end

      session_id = @order.stripe_checkout_session_id
      ExpireOrderCheckout.new(@order).call
      @order.with_lock do
        unless @order.pending? && @order.stripe_checkout_session_id == session_id
          raise InvalidTransition, "Payment state changed during cancellation. Review the order and Stripe."
        end
        transition!(:cancelled, from: %w[pending])
      end
    end
  rescue CommercialCheckoutAccess::Closed, StripeOrderLock::Busy, ExpireOrderCheckout::Unavailable => error
    raise InvalidTransition, error.message
  end

  private

  def transition!(status, from:, timestamp: nil)
    CommercialCheckoutAccess.historical!(@order)
    @order.with_lock do
      CommercialCheckoutAccess.historical!(@order)
      return false if @order.status == status.to_s
      unless from.include?(@order.status)
        raise InvalidTransition, "Cannot change #{@order.status} order to #{status}"
      end

      attributes = { status: status }
      attributes[timestamp] = Time.current if timestamp
      @order.update!(attributes)
      OrderMailer.public_send("order_#{status}", @order).deliver_later
      true
    end
  rescue CommercialCheckoutAccess::Closed => error
    raise InvalidTransition, error.message
  end
end
