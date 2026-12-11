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

  def block_shipping!(administrator:)
    with_shipping_hold_lock do
      raise InvalidTransition, "Seule une commande payée peut être bloquée pour l’expédition." unless @order.payment_recorded?
      next false if @order.shipping_blocked?

      @order.shipping_holds.create!(blocked_by: administrator)
      true
    end
  end

  def release_shipping_hold!(administrator:, hold_id:)
    with_shipping_hold_lock do
      hold = @order.shipping_holds.active.first
      next false unless hold

      unless hold.id.to_s == hold_id
        raise InvalidTransition, "Le blocage a changé. Vérifiez le blocage affiché avant de le lever."
      end

      hold.update!(released_at: [ Time.current, hold.created_at ].max, released_by: administrator)
      true
    end
  end

  def cancel!
    StripeOrderLock.synchronize(@order) do
      @order.reload
      CommercialCheckoutAccess.historical!(@order)
      return false if @order.cancelled?
      unless @order.pending?
        raise InvalidTransition, transition_error(:cancelled)
      end
      if @order.stripe_checkout_creation_pending?
        raise InvalidTransition, "Récupérez la demande de création de la session de paiement avant d’annuler."
      end
      if @order.stripe_payment_intent_id.present?
        raise InvalidTransition, "Vérifiez le paiement existant auprès de Stripe avant d’annuler."
      end

      session_id = @order.stripe_checkout_session_id
      ExpireOrderCheckout.new(@order).call
      @order.with_lock do
        unless @order.pending? && @order.stripe_checkout_session_id == session_id
          raise InvalidTransition, "L’état du paiement a changé pendant l’annulation. Vérifiez la commande et le paiement dans Stripe."
        end
        transition!(:cancelled, from: %w[pending])
      end
    end
  rescue CommercialCheckoutAccess::Closed, StripeOrderLock::Busy, ExpireOrderCheckout::Unavailable => error
    raise InvalidTransition, error.message
  end

  private

  # The import holds the same lock through the Sendcloud response and local save.
  def with_shipping_hold_lock(&change)
    StripeOrderLock.synchronize(@order) { @order.with_lock(&change) }
  end

  def transition_error(target)
    I18n.t("orders.invalid_transition",
      from: I18n.t("orders.statuses.#{@order.status}"),
      to: I18n.t("orders.statuses.#{target}"))
  end

  def transition!(status, from:, timestamp: nil)
    CommercialCheckoutAccess.historical!(@order)
    @order.with_lock do
      CommercialCheckoutAccess.historical!(@order)
      return false if @order.status == status.to_s
      unless from.include?(@order.status)
        raise InvalidTransition, transition_error(status)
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
