require "timeout"

class CommercialCheckoutCancellation
  class Uncertain < StandardError; end

  def initialize(order:, client: nil, sandbox: nil)
    @sandbox = sandbox
    @order, @client = order, client
    CommercialCheckoutAccess.rehearsal!(sandbox: @sandbox, order: @order)
  end

  def call
    CommercialCheckoutAccess.rehearsal!(sandbox: @sandbox, order: @order)
    raise Uncertain, "Transaction SQL interdite." if Order.connection.transaction_open?
    Order.uncached do
      StripeOrderLock.synchronize(@order) do
        @order.reload
        return false if @order.cancelled?
        validate_order!
        generations = @order.stripe_checkout_attempts.order(:generation).to_a
        identities = generations.map { |attempt| identity(attempt) }
        proofs = generations.map { |attempt| nonpayment_proof(attempt) }
        @order.with_lock do
          validate_order!
          current = @order.stripe_checkout_attempts.order(:generation).to_a
          raise Uncertain, "Les générations Stripe ont changé." unless current.map { |attempt| identity(attempt) } == identities
          proof = proofs.compact.last || { "source" => "no_checkout", "checked_at" => Time.current.iso8601(6),
            "checkout_session_id" => nil, "payment_intent_id" => nil }
          proof = proof.merge("generations" => proofs.compact)
          @order.update!(status: :cancelled, stripe_checkout_session_id: proof.fetch("checkout_session_id"))
          PromotionReservations.new.release!(order_id: @order.id, proof: proof, reason: "Non-payabilité vérifiée") if @order.promotion_reservation
          # Never-emitted generations cannot satisfy 21N's remote nonpayable state;
          # the cancelled Order is the barrier against any future emission.
          current.each do |attempt|
            next if attempt.nonpayable?
            observation = proofs[attempt.generation - 1]
            if observation
              attempt.update!(status: :nonpayable, nonpayable_at: Time.current, verified_at: Time.current,
                nonpayment_proof: observation, last_error_code: nil)
            else
              attempt.update!(status: :review, reviewed_at: Time.current, last_error_code: "cancelled_before_emission")
            end
          end
          CommercialCheckoutNotifications.enqueue(:order_cancelled, @order)
          true
        end
      rescue Uncertain, Stripe::StripeError, Timeout::Error
        retain_capacity!
        raise Uncertain, "Annulation incertaine : quota conservé, rapprochement requis.", cause: nil
      end
    end
  rescue StripeOrderLock::Busy => error
    raise Uncertain, error.message
  end

  private

  def validate_order!
    unless @order.commercial_version.present? && @order.pending? && @order.paid_at.nil? &&
        @order.stripe_payment_intent_id.blank? && @order.stripe_checkout_session_id.blank? &&
        !@order.stripe_checkout_creation_pending? && @order.stripe_checkout_creation_started_at.nil? && !@order.payment_review_required?
      raise Uncertain, "État de paiement incompatible avec l’annulation."
    end
  end

  def identity(attempt)
    attempt.attributes.slice("id", "generation", "status", "stripe_session_id", "first_sent_at", "updated_at")
  end

  def nonpayment_proof(attempt)
    StripeCheckoutRequest.verify!(attempt, @order)
    @sandbox&.verify_attempt!(attempt)
    unless attempt.first_sent_at
      raise Uncertain, "Session sans marqueur d’émission." if attempt.stripe_session_id.present?
      return
    end
    raise Uncertain, "Création Stripe de résultat inconnu." if attempt.stripe_session_id.blank?
    unless @client
      settings = StripeCheckoutRequest::Settings.load(attempt_token: @order.checkout_attempt&.token)
      raise Uncertain, "Configuration Stripe différente de la génération." unless settings.snapshot == attempt.configuration_snapshot
      @client = StripeCheckoutRequest::Settings.client(settings: settings, order: @order)
    end
    options = { stripe_version: attempt.api_version }
    checkout = network { @client.v1.checkout.sessions.retrieve(attempt.stripe_session_id, {}, options) }
    verify_session_identity!(checkout, attempt)
    if checkout.status == "open" && checkout.payment_status == "unpaid"
      begin
        network { @client.v1.checkout.sessions.expire(checkout.id, {}, options) }
      rescue Stripe::InvalidRequestError
        # Only the fresh retrieve below decides after a concurrent payment/expiry.
      end
      checkout = network { @client.v1.checkout.sessions.retrieve(attempt.stripe_session_id, {}, options) }
      verify_session_identity!(checkout, attempt)
    end
    unless checkout.status == "expired" && checkout.payment_status == "unpaid"
      raise Uncertain, "Session encore payable ou inconnue."
    end
    intent_id = checkout.payment_intent
    intent_id = intent_id.id if intent_id && !intent_id.is_a?(String)
    if intent_id
      raise Uncertain unless intent_id.is_a?(String) && intent_id.present?
      intent = network { @client.v1.payment_intents.retrieve(intent_id, {}, options) }
      raise Uncertain unless intent.id == intent_id && intent.status == "canceled"
    end
    { "source" => "stripe", "checked_at" => Time.current.iso8601(6), "checkout_session_id" => checkout.id,
      "checkout_status" => "expired", "payment_status" => "unpaid", "payment_intent_id" => intent_id,
      "payment_intent_status" => intent_id ? "canceled" : nil, "generation" => attempt.generation }
  rescue NoMethodError, KeyError, StripeCheckoutRequest::Invalid
    raise Uncertain, "Preuve de non-payabilité incomplète."
  end

  def verify_session_identity!(checkout, attempt)
    unless checkout.id == attempt.stripe_session_id && checkout.mode == "payment" && checkout.currency == "eur" &&
        checkout.amount_total.is_a?(Integer) && checkout.amount_total == attempt.total_cents &&
        checkout.client_reference_id == @order.id.to_s && checkout.metadata.to_h.stringify_keys == attempt.request_payload.fetch("metadata") &&
        checkout.livemode == attempt.configuration_snapshot.fetch("livemode")
      raise Uncertain, "Identité de session Stripe inconnue."
    end
  end

  def network
    raise Uncertain, "Transaction SQL interdite." if Order.connection.transaction_open?
    yield
  end

  def retain_capacity!
    @order.with_lock do
      reservation = @order.promotion_reservation
      if @order.pending? && reservation && !reservation.confirmed?
        PromotionReservations.new.review!(order_id: @order.id, reason: "Cancellation uncertain; capacity retained")
      end
      if @order.pending?
        attempt = @order.stripe_checkout_attempts.order(:generation).last
        if attempt && !attempt.nonpayable?
          attempt.update!(status: :review, reviewed_at: Time.current, last_error_code: "cancellation_uncertain")
        end
      end
    end
  end
end
