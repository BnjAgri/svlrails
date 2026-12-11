require "timeout"

# Frozen requests and generations; emission requires public or sandbox authority.
class PrepareStripeCheckoutSession
  Invalid = StripeCheckoutRequest::Invalid

  def initialize(order:, settings: nil, client: nil, sandbox: nil)
    @order = order
    @settings = settings
    @client = client
    @sandbox = sandbox
  end

  def prepare!
    CommercialCheckoutAccess.rehearsal!(sandbox: @sandbox, order: @order)
    synchronize { prepare_locked! }
  end

  def call
    if @sandbox
      CommercialCheckoutAccess.rehearsal!(sandbox: @sandbox, order: @order)
      raise Invalid, :preparatory_only unless @client
    else
      if Rails.env.test?
        raise Invalid, :preparatory_only unless @client
      else
        begin
          CommercialCheckoutAccess.public!
        rescue CommercialCheckoutAccess::Closed
          raise Invalid, :preparatory_only
        end
      end
    end
    synchronize do
      @attempt = prepare_locked!
      raise Invalid, :reconciliation_required if @attempt.review? || @attempt.completed?
      verify_request!
      @client ||= StripeCheckoutRequest::Settings.client(settings: @settings, order: @order)
      if @attempt.stripe_session_id
        checkout = network { sessions.retrieve(@attempt.stripe_session_id, {}, request_options) }
        verify_remote!(checkout, expected_id: @attempt.stripe_session_id)
        if checkout.status == "open" && checkout.payment_status == "unpaid"
          record_session!(checkout)
          next checkout
        end
        if checkout.status == "expired" && checkout.payment_status == "unpaid"
          proof = nonpayment_proof!(checkout)
          replace_locked!(proof)
        else
          record_session!(checkout)
          reconcile!(:payment_pending_reconciliation)
        end
      end
      emit!
    end
  rescue Stripe::StripeError, Timeout::Error => error
    # The persisted creating state remains potentially payable. An HTTP error,
    # including a definitive-looking API error, never authorizes a new key.
    @attempt&.update!(last_error_code: error.class.name)
    raise Invalid, :network_uncertain
  end

  private

  def synchronize
    Order.connection_pool.with_connection do |connection|
      raise Invalid, :sql_transaction_forbidden if connection.transaction_open?
      # Advisory lock functions have side effects and must never use Rails' query
      # cache, including a retry after Busy on the same PostgreSQL connection.
      Order.uncached { StripeOrderLock.synchronize(@order) { yield } }
    end
  end

  def validate_order!(order)
    @sandbox&.verify!(order: order)
    CommercialCheckoutAccess.live_order!(order) unless @sandbox || Rails.env.test?
    raise Invalid, :legacy_contract unless order.commercial_version.present? && order.currency == "EUR"
    raise Invalid, :order_not_pending unless order.pending? && order.paid_at.nil? && !order.payment_review_required?
    if order.stripe_checkout_session_id.present? || order.stripe_payment_intent_id.present? ||
        order.stripe_checkout_creation_pending? || order.stripe_checkout_creation_started_at.present?
      raise Invalid, :legacy_payment_requires_reconciliation
    end
  end

  def prepare_locked!
    Order.transaction do
      order = Order.lock.find(@order.id)
      validate_order!(order)
      previous = StripeCheckoutAttempt.where(order_id: order.id).order(generation: :desc).lock.first
      if previous && !previous.nonpayable?
        next previous
      end
      if previous
        StripeCheckoutRequest.verify!(previous, order)
        attributes = StripeCheckoutRequest.successor(previous)
      else
        attributes = StripeCheckoutRequest.build(order: order, generation: 1, settings: @settings)
      end
      create_generation!(order, previous, attributes)
    end
  end

  def create_generation!(order, previous, attributes)
    if @sandbox && (attributes.fetch(:api_version) != StripeSandboxAccess::API_VERSION ||
        attributes.fetch(:configuration_snapshot).fetch("livemode") != false)
      raise Invalid, :unverified_configuration
    end
    generation = previous ? previous.generation + 1 : 1
    prefix = @sandbox ? "sandbox-#{@sandbox.run.reference}-" : "commercial-"
    StripeCheckoutAttempt.create!(attributes.merge(order: order, previous_attempt: previous,
      generation: generation, idempotency_key: "#{prefix}order-#{order.id}-generation-#{generation}"))
  end

  def verify_request!
    @order.reload
    validate_order!(@order)
    StripeCheckoutRequest.verify!(@attempt, @order)
    @sandbox&.verify_attempt!(@attempt)
    if @settings
      raise Invalid, :unverified_configuration unless @settings.instance_of?(StripeCheckoutRequest::Settings)
      raise Invalid, :below_minimum if @attempt.total_cents < @settings.snapshot.fetch("minimum_cents")
    end
    if @attempt.configuration_snapshot["livemode"] || !Rails.env.test? && !@sandbox
      StripeCheckoutRequest::Settings.verify_live!(@settings, order: @order)
      raise Invalid, :unverified_configuration unless @attempt.configuration_snapshot == @settings.snapshot
    end
  rescue Invalid => error
    reconcile!(error.code)
  end

  def emit!
    verify_request!
    if @attempt.first_sent_at && @attempt.first_sent_at < 23.hours.ago
      reconcile!(:uncertain_creation_too_old)
    end
    @attempt.with_lock do
      now = Time.current
      @attempt.update!(status: :creating, first_sent_at: @attempt.first_sent_at || now,
        last_sent_at: now, last_error_code: nil)
    end
    # Pass a copy: SDK coercion must not mutate the persisted request used on retry.
    checkout = network { sessions.create(@attempt.request_payload.deep_dup, request_options) }
    verify_remote!(checkout)
    record_session!(checkout)
    reconcile!(:unexpected_created_session) unless checkout.status == "open" && checkout.payment_status == "unpaid"
    checkout
  end

  def verify_remote!(checkout, expected_id: nil)
    unless checkout.id.is_a?(String) && checkout.id.present? && (expected_id.nil? || checkout.id == expected_id) &&
        (!@sandbox || checkout.id.start_with?("cs_test_")) &&
        (!@attempt.configuration_snapshot.fetch("livemode") || checkout.id.start_with?("cs_live_")) &&
        checkout.mode == "payment" && checkout.currency == "eur" && checkout.amount_total.is_a?(Integer) &&
        checkout.amount_total == @attempt.total_cents && checkout.client_reference_id == @attempt.order_id.to_s &&
        checkout.livemode == @attempt.configuration_snapshot.fetch("livemode") &&
        checkout.metadata.to_h.stringify_keys == @attempt.request_payload.fetch("metadata")
      reconcile!(:session_mismatch)
    end
    unless %w[open complete expired].include?(checkout.status) && %w[paid unpaid no_payment_required].include?(checkout.payment_status)
      reconcile!(:session_mismatch)
    end
    if StripeCheckoutAttempt.where(stripe_session_id: checkout.id).where.not(id: @attempt.id).exists?
      reconcile!(:session_already_known)
    end
  rescue NoMethodError, KeyError, TypeError
    reconcile!(:session_mismatch)
  end

  def record_session!(checkout)
    changed = false
    Order.transaction do
      order = Order.lock.find(@order.id)
      @attempt.lock!
      begin
        validate_order!(order)
        StripeCheckoutRequest.verify!(@attempt, order)
      rescue Invalid
        changed = true
      end
      now = Time.current
      attributes = { stripe_session_id: checkout.id, session_recorded_at: @attempt.session_recorded_at || now, verified_at: now }
      if changed
        attributes.merge!(status: :review, reviewed_at: now, last_error_code: "order_changed_during_network")
      else
        attributes.merge!(status: checkout.status == "open" && checkout.payment_status == "unpaid" ? :open : :completed,
          last_error_code: nil)
      end
      @attempt.update!(attributes)
    end
    raise Invalid, :order_changed_during_network if changed
  end

  def nonpayment_proof!(checkout)
    intent_id = checkout.payment_intent
    intent_id = intent_id.id if intent_id && !intent_id.is_a?(String)
    if intent_id
      reconcile!(:payment_uncertain) unless intent_id.is_a?(String) && intent_id.present?
      intent = network { @client.v1.payment_intents.retrieve(intent_id, {}, request_options) }
      reconcile!(:payment_uncertain) unless intent.id == intent_id && intent.status == "canceled"
    end
    { "source" => "stripe", "checked_at" => Time.current.iso8601(6), "checkout_session_id" => checkout.id,
      "checkout_status" => "expired", "payment_status" => "unpaid", "payment_intent_id" => intent_id,
      "payment_intent_status" => intent_id ? "canceled" : nil }
  rescue NoMethodError
    reconcile!(:payment_uncertain)
  end

  def replace_locked!(proof)
    Order.transaction do
      order = Order.lock.find(@order.id)
      validate_order!(order)
      @attempt.lock!
      StripeCheckoutRequest.verify!(@attempt, order)
      raise Invalid, :reconciliation_required unless @attempt.open? && @attempt.stripe_session_id == proof.fetch("checkout_session_id")
      @attempt.update!(status: :nonpayable, nonpayable_at: Time.current, verified_at: Time.current,
        nonpayment_proof: proof, last_error_code: nil)
      @attempt = create_generation!(order, @attempt, StripeCheckoutRequest.successor(@attempt))
    end
  end

  def reconcile!(code)
    @attempt.update!(status: :review, reviewed_at: Time.current, last_error_code: code.to_s) if @attempt
    raise Invalid, code
  end

  def sessions
    @client.v1.checkout.sessions
  end

  def request_options
    { idempotency_key: @attempt.idempotency_key, stripe_version: @attempt.api_version }
  end

  def network
    raise Invalid, :sql_transaction_forbidden if Order.connection.transaction_open?
    yield
  end
end
