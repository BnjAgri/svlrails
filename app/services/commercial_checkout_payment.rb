# Called inside the authenticated webhook's Order transaction. No network,
# catalogue lookup or monetary recalculation, including while new sales are shut.
class CommercialCheckoutPayment
  Invalid = ProcessStripeWebhook::InvalidEvent

  def initialize(order:, event:, checkout:, sandbox: nil)
    @sandbox = sandbox
    @order, @event, @checkout = order, event, checkout
    CommercialCheckoutAccess.settlement!(sandbox: @sandbox, order: @order)
  end

  def call
    CommercialCheckoutAccess.settlement!(sandbox: @sandbox, order: @order)
    @order.with_lock do
      attempt = verified_attempt!
      intent = @checkout["payment_intent"]
      intent = intent["id"] if intent.is_a?(Hash)
      raise Invalid, "Missing payment identity" unless intent.is_a?(String) && intent.present?

      reason = if @checkout["amount_total"] != attempt.total_cents || @checkout["currency"] != "eur"
        "amount_or_currency_mismatch"
      elsif @order.cancelled?
        "late_payment"
      elsif @order.paid? || @order.sent? || @order.done?
        "distinct_payment" unless @order.stripe_payment_intent_id == intent && @order.stripe_checkout_session_id == @checkout["id"]
      elsif attempt.nonpayable? || attempt.generation != @order.stripe_checkout_attempts.maximum(:generation)
        "previous_generation_payment"
      elsif @order.payment_review_required?
        "payment_requires_review"
      end
      return incident!(attempt, intent, reason) if reason
      return unless @order.pending?

      now = Time.current
      @order.update!(status: :paid, paid_at: now, stripe_payment_intent_id: intent,
        stripe_checkout_session_id: @checkout.fetch("id"))
      if @order.promotion_reservation
        PromotionReservations.new.confirm!(order_id: @order.id)
      elsif @order.promotion_snapshot.present?
        raise Invalid, "Missing promotion reservation"
      end
      attempt.update!(session_identity(attempt).merge(status: :completed, verified_at: now))
      CommercialCheckoutNotifications.enqueue(:order_paid, @order)
      CommercialCheckoutNotifications.enqueue(:admin_order_paid, @order)
      if @checkout["livemode"] && !@sandbox
        ActiveRecord.after_all_transactions_commit { UmamiJob.record("purchase", attempt.total_cents) }
      end
      true
    end
  end

  private

  def verified_attempt!
    metadata = @checkout["metadata"]
    generation = metadata.is_a?(Hash) && metadata["payment_generation"]
    unless generation.is_a?(String) && generation.match?(/\A[1-9]\d*\z/) &&
        @event["id"].is_a?(String) && @event["id"].present? && @checkout["mode"] == "payment" && @checkout["status"] == "complete" &&
        @checkout["id"].is_a?(String) && @checkout["id"].present? && @checkout["client_reference_id"] == @order.id.to_s &&
        @checkout["amount_total"].is_a?(Integer) && @checkout["amount_total"].between?(0, CommercialMoney::MAX_CENTS) &&
        @checkout["currency"].is_a?(String) && @checkout["currency"].present?
      raise Invalid, "Invalid commercial payment envelope"
    end
    attempt = @order.stripe_checkout_attempts.find_by!(generation: generation.to_i)
    StripeCheckoutRequest.verify!(attempt, @order)
    @sandbox&.verify_attempt!(attempt)
    unless @checkout["metadata"] == attempt.request_payload.fetch("metadata") &&
        [ true, false ].include?(attempt.configuration_snapshot["livemode"]) &&
        @checkout["livemode"] == attempt.configuration_snapshot["livemode"] &&
        @event["livemode"] == attempt.configuration_snapshot["livemode"] &&
        (!attempt.configuration_snapshot["livemode"] || @checkout["id"].start_with?("cs_live_")) &&
        attempt.first_sent_at && (attempt.stripe_session_id.nil? || attempt.stripe_session_id == @checkout["id"])
      raise Invalid, "Payment does not match the persisted generation"
    end
    # A webhook may beat the create response. Its signed generation, frozen
    # request and first-send marker identify the session. Persist that identity
    # after promotion locks, in the same transaction as payment or incident.
    attempt
  rescue StripeCheckoutRequest::Invalid
    raise Invalid, "Invalid persisted commercial request"
  end

  def incident!(attempt, intent, reason)
    attributes = { stripe_event_id: @event.fetch("id"), event_type: @event.fetch("type"),
      checkout_session_id: @checkout.fetch("id"), payment_intent_id: intent,
      amount_cents: @checkout.fetch("amount_total"), currency: @checkout.fetch("currency"), reason: reason }
    existing = @order.stripe_payment_incidents.find_by(stripe_event_id: attributes[:stripe_event_id])
    if existing
      unless attributes.all? { |field, value| existing.public_send(field) == value }
        raise Invalid, "Event identity already used for another payment observation"
      end
      return existing
    end
    first_alert = !@order.stripe_payment_incidents.exists?(checkout_session_id: attributes[:checkout_session_id], payment_intent_id: intent)
    incident = @order.stripe_payment_incidents.create!(attributes)
    reservation = @order.promotion_reservation
    if reservation && !reservation.confirmed?
      PromotionReservations.new.review!(order_id: @order.id, reason: "Financial incident: #{reason}; capacity retained, reconcile quota")
    end
    # An older nonpayable generation must retain that state: changing it to review
    # would violate the one-potential-payment index when a successor exists.
    unless attempt.nonpayable?
      attempt.update!(session_identity(attempt).merge(status: :review, reviewed_at: Time.current, last_error_code: reason))
    end
    CommercialCheckoutNotifications.enqueue(:payment_review_required, incident) if first_alert
    incident
  end

  def session_identity(attempt)
    { stripe_session_id: @checkout.fetch("id"), session_recorded_at: attempt.session_recorded_at || Time.current }
  end
end
