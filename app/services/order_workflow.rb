class OrderWorkflow
  class InvalidTransition < StandardError; end

  def initialize(order)
    @order = order
  end

  # Call only after server-side payment verification (currently ProcessStripeWebhook).
  def mark_paid!(payment_intent_id: nil)
    @order.with_lock do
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
    transition!(:cancelled, from: %w[pending paid])
  end

  private

  def transition!(status, from:, timestamp: nil)
    @order.with_lock do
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
  end
end
