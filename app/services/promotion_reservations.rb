# Internal persistence API only. No payment verification, network, jobs or checkout wiring.
# Existing orders: Order -> PromotionCode -> PromotionReservation. A future new-order
# transaction may already hold CheckoutAttempt -> PromotionCode -> Products, provided
# the Order passed here was inserted by that transaction and is not yet visible.
class PromotionReservations
  class Invalid < StandardError
    attr_reader :code

    def initialize(code)
      @code = code
      super("Promotion reservation: #{code}")
    end
  end

  def reserve!(order_id:, promotion_code_id:, check_after: nil)
    transaction do
      order = Order.lock.find(order_id)
      promotion = PromotionCode.lock.find(promotion_code_id)
      existing = PromotionReservation.lock.find_by(order_id: order.id)
      if existing
        reject!(:different_code) unless existing.promotion_code_id == promotion.id
        next existing
      end
      reject!(:already_confirmed) if PromotionCodeRedemption.exists?(order_id: order.id)
      reject!(:invalid_order) unless order.pending? && order.commercial_version.present? &&
        order.stripe_checkout_session_id.blank? && order.stripe_payment_intent_id.blank? &&
        !order.stripe_checkout_creation_pending? && order.stripe_checkout_creation_started_at.nil?

      now = Time.current
      code_discount = validate_conditions!(order, promotion, now)
      validate_capacity!(promotion, normalized_email(order))
      PromotionReservation.create!(order: order, promotion_code: promotion,
        customer_email: normalized_email(order), discount_cents: code_discount,
        promotion_snapshot: order.promotion_snapshot, held_at: now, check_after: check_after)
    end
  end

  # Future caller must authenticate the payment first and update Order in the SAME
  # outer transaction. A local paid status by itself is not a payment proof.
  def confirm!(order_id:)
    with_reservation(order_id) do |order, _promotion, reservation|
      reject!(:review_required) if order.cancelled? || reservation.released_at.present?
      reject!(:payment_not_recorded) unless (order.paid? || order.sent? || order.done?) && order.paid_at
      if reservation.confirmed?
        validate_redemption!(reservation, reservation.promotion_code_redemption)
        next reservation
      end

      redemption = PromotionCodeRedemption.find_by(order_id: order.id)
      if redemption
        validate_redemption!(reservation, redemption)
      else
        redemption = PromotionCodeRedemption.create!(promotion_code_id: reservation.promotion_code_id,
          order: order, customer_email: reservation.customer_email, discount_cents: reservation.discount_cents,
          promotion_snapshot: reservation.promotion_snapshot, confirmed_at: order.paid_at)
      end
      reservation.update!(status: :confirmed, confirmed_at: redemption.confirmed_at,
        promotion_code_redemption: redemption, check_after: nil)
      reservation
    end
  end

  # proof is a SERVER-provided observation, obtained under StripeOrderLock outside
  # SQL, then checked against the cancelled order here. Never accept browser data.
  def release!(order_id:, proof:, reason:)
    with_reservation(order_id) do |order, _promotion, reservation|
      reject!(:confirmed_reservation) if reservation.confirmed?
      next reservation if reservation.released?
      reject!(:reason_required) if reason.to_s.strip.empty?
      validate_release!(order, reservation, proof)
      reservation.update!(status: :released, released_at: Time.current, reason: reason,
        release_proof: proof, check_after: nil)
      reservation
    end
  end

  # released -> review deliberately re-blocks capacity for a late payment incident,
  # even if a quota has since been allocated. No ledger entry or order reopening.
  def review!(order_id:, reason:, check_after: nil)
    with_reservation(order_id) do |_order, _promotion, reservation|
      reject!(:confirmed_reservation) if reservation.confirmed?
      reject!(:reason_required) if reason.to_s.strip.empty?
      next reservation if reservation.review? && reservation.reason == reason && reservation.check_after == check_after
      reservation.update!(status: :review, reviewed_at: Time.current, reason: reason, check_after: check_after)
      reservation
    end
  end

  # Fresh, consistent snapshot. Locks end at the caller's transaction boundary;
  # this is not a promise that the state cannot change after that boundary.
  def read(order_id:)
    with_reservation(order_id) do |_order, _promotion, reservation|
      reservation.readonly!
      reservation
    end
  end

  private

  def transaction(&block)
    PromotionReservation.transaction(requires_new: true, &block)
  end

  def with_reservation(order_id)
    transaction do
      order = Order.lock.find(order_id)
      identity = PromotionReservation.find_by!(order_id: order.id)
      promotion = PromotionCode.lock.find(identity.promotion_code_id)
      reservation = PromotionReservation.lock.find(identity.id)
      yield order, promotion, reservation
    end
  end

  def validate_conditions!(order, promotion, now)
    reject!(:inactive_code) unless promotion.active?
    reject!(:not_started) if promotion.starts_at && now < promotion.starts_at
    reject!(:expired) if promotion.ends_at && now >= promotion.ends_at
    quantity_discount = order.promotion_snapshot.is_a?(Hash) ? order.promotion_snapshot.fetch("quantity_discount_cents", 0) : 0
    reject!(:amount_mismatch) unless quantity_discount.is_a?(Integer) && quantity_discount.between?(0, order.subtotal_cents)
    code_basis = order.subtotal_cents - quantity_discount
    minimum = promotion.minimum_subtotal_cents
    reject!(:insufficient_subtotal) if minimum && code_basis < minimum
    reject!(:customer_required) unless normalized_email(order).match?(URI::MailTo::EMAIL_REGEXP)
    expected = promotion.commercial_snapshot.merge("customer_email" => promotion.once_per_customer? ? normalized_email(order) : nil)
    expected["quantity_discount_cents"] = quantity_discount if quantity_discount.positive?
    reject!(:conditions_changed) unless order.promotion_snapshot == expected
    discount = CommercialMoney.discount_cents(subtotal_cents: code_basis,
      discount_percent: promotion.discount_percent, fixed_amount_cents: promotion.fixed_amount_cents)
    reject!(:amount_mismatch) unless quantity_discount + discount == order.discount_cents
    discount
  end

  def validate_capacity!(promotion, email)
    confirmed = PromotionCodeRedemption.where(promotion_code_id: promotion.id)
    blocking = PromotionReservation.blocking.where(promotion_code_id: promotion.id)
    reject!(:quota_reached) if promotion.max_uses && confirmed.count + blocking.count >= promotion.max_uses
    if promotion.once_per_customer? && (confirmed.exists?(customer_email: email) || blocking.exists?(customer_email: email))
      reject!(:already_used)
    end
  end

  def validate_redemption!(reservation, redemption)
    fields = %w[promotion_code_id order_id customer_email discount_cents promotion_snapshot]
    reject!(:ledger_mismatch) unless redemption && fields.all? { |field| redemption[field] == reservation[field] }
  end

  def validate_release!(order, reservation, proof)
    reject!(:cancellation_required) unless order.cancelled?
    reject!(:payment_uncertain) if order.paid_at || order.stripe_checkout_creation_pending? ||
      order.stripe_checkout_creation_started_at || order.stripe_payment_intent_id.present? || order.payment_review_required?
    reject!(:invalid_proof) unless proof.is_a?(Hash)
    checked_at = Time.iso8601(proof.fetch("checked_at"))
    reject!(:invalid_proof) unless checked_at >= [ reservation.held_at, reservation.reviewed_at ].compact.max && checked_at <= Time.current &&
      proof["checkout_session_id"] == order.stripe_checkout_session_id
    if order.stripe_checkout_session_id.present?
      reject!(:invalid_proof) unless proof["source"] == "stripe" && proof["checkout_status"] == "expired" &&
        proof["payment_status"] == "unpaid" && proof.key?("payment_intent_id") &&
        (proof["payment_intent_id"].nil? ||
          (proof["payment_intent_id"].is_a?(String) && proof["payment_intent_id"].present? && proof["payment_intent_status"] == "canceled"))
    else
      reject!(:invalid_proof) unless proof["source"] == "no_checkout" && proof["payment_intent_id"].nil?
    end
  rescue KeyError, ArgumentError, TypeError
    reject!(:invalid_proof)
  end

  def normalized_email(order)
    order.customer_email.to_s.strip.downcase
  end

  def reject!(code)
    raise Invalid, code
  end
end
