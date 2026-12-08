# Explicit console/runner operations only. Preparing local data never opens a socket.
class StripeSandboxBench
  Closed = CommercialCheckoutAccess::Closed

  def self.prepare!(confirmation:)
    StripeSandboxAccess.confirm!(confirmation)
    run = StripeSandboxRun.transaction do
      reference = "SVL-SANDBOX-#{SecureRandom.hex(16)}"
      product = Product.create!(name: "RECETTE SANDBOX — sans marchandise", sku: reference,
        slug: reference.downcase, price_cents: 1750, active: true)
      promotion = PromotionCode.create!(code: reference, fixed_amount_cents: 100,
        active: true, max_uses: 1, once_per_customer: true)
      StripeSandboxRun.new(reference: reference, product: product, promotion_code: promotion,
        account_id: ENV.fetch("SVL_STRIPE_SANDBOX_ACCOUNT"),
        key_fingerprint: Digest::SHA256.hexdigest(Rails.application.config.x.stripe.secret_key),
        operator_confirmed_at: Time.current).tap(&:seal!)
    end
    bench = new(run)
    bench.create_local_order!
    bench
  end

  def initialize(run)
    @access = StripeSandboxAccess.for_run(run)
  end

  def run
    @access.run
  end

  def create_local_order!
    @access.verify!
    raise Closed, "Recette déjà préparée ou archivée." if run.order_id || run.archived_at
    delivery = StripeSandboxDelivery.new(@access)
    session = { cart: {}, checkout_owner_token: SecureRandom.hex(32) }
    SessionCart.new(session).add(run.product_id, 2)
    rule = { rate_bps: 550, reference: run.reference, validation_state: "pending_validation" }
    service = CommercialCheckout.for_sandbox(sandbox: @access, session: session, email: run.email,
      settings: settings, parcels: delivery.parcels, delivery_factory: ->(_profile) { delivery },
      fiscal: { version: "21OB2-synthetic", reference: run.reference, validation_state: "pending_validation",
        products: { run.product.sku => rule }, shipping: rule.merge(classification: "synthetic-only") })
    request = Delivery::Request.new(StripeSandboxDelivery::ATTRIBUTES)
    quote = service.quote!(request: request, token: run.reference, promotion_code: run.promotion_code.code)
    service.create!(quote_digest: quote.quote_digest, request: request, token: run.reference, promotion_code: run.promotion_code.code)
    # Freeze a generation locally, still without constructing a real SDK client.
    stripe_service.prepare!
  end

  def emit!(confirmation:)
    confirm_action!(confirmation, "CREATE")
    checkout = stripe_service(client: verified_client!).call
    unless checkout.id.start_with?("cs_test_") && checkout.url.is_a?(String) &&
        URI.parse(checkout.url).then { |uri| uri.is_a?(URI::HTTPS) && uri.host == "checkout.stripe.com" && uri.userinfo.nil? }
      raise Closed, "URL Checkout sandbox absente ou incohérente ; rapprocher la génération."
    end
    checkout.url
  end

  def cancel!(confirmation:)
    confirm_action!(confirmation, "EXPIRE")
    CommercialCheckoutCancellation.new(order: run.order, sandbox: @access, client: verified_client!).call
  end

  def archive!(confirmation:)
    confirm_action!(confirmation, "ARCHIVE")
    run.order.with_lock do
      order = run.order.reload
      unless (order.paid? || order.cancelled?) && !order.payment_review_required? &&
          !order.stripe_checkout_attempts.where(status: :review).exists?
        raise Closed, "Paiement ou rapprochement encore ouvert : archivage refusé."
      end
      run.promotion_code.update!(active: false)
      run.product.update!(active: false)
      run.update!(archived_at: Time.current)
    end
  end

  def status
    @access.verify!(order: run.order)
    order = run.order.reload
    { reference: run.reference, account_id: run.account_id, order_id: order.id, status: order.status, paid_at: order.paid_at,
      total_cents: order.total_cents, shipping_cents: order.shipping_cents, discount_cents: order.discount_cents,
      session_id: order.stripe_checkout_session_id, payment_intent_id: order.stripe_payment_intent_id,
      promotion: order.promotion_reservation&.status, archived_at: run.archived_at,
      generations: order.stripe_checkout_attempts.order(:generation).map { |attempt|
        attempt.attributes.slice("generation", "api_version", "idempotency_key", "request_digest", "status", "stripe_session_id", "last_error_code")
      }, notifications: run.stripe_sandbox_notifications.order(:id).pluck(:notification),
      incidents: order.stripe_payment_incidents.count }
  end

  private

  def settings
    StripeCheckoutRequest::Settings.new(success_url: "https://example.invalid/#{run.reference}/success?session_id={CHECKOUT_SESSION_ID}",
      cancel_url: "https://example.invalid/#{run.reference}/cancel", minimum_cents: 50,
      api_version: StripeSandboxAccess::API_VERSION, livemode: false, verified: true, reference: run.reference,
      payment_method_types: [ "card" ])
  end

  def stripe_service(client: nil)
    PrepareStripeCheckoutSession.new(order: run.order, settings: settings, client: client, sandbox: @access)
  end

  def confirm_action!(confirmation, action)
    @access.verify!(order: run.order)
    unless confirmation == "#{action} #{run.reference}" && run.archived_at.nil?
      raise Closed, "Confirmation explicite de l’opération requise, recette non archivée."
    end
  end

  def verified_client!
    @access.verify!(order: run.order)
    raise Closed, "Transaction SQL interdite avant Stripe." if Order.connection.transaction_open?
    client = Stripe::StripeClient.new(Rails.application.config.x.stripe.secret_key,
      stripe_version: StripeSandboxAccess::API_VERSION, api_base: "https://api.stripe.com")
    options = { stripe_version: StripeSandboxAccess::API_VERSION }
    account = client.v1.accounts.retrieve_current({}, options)
    balance = client.v1.balance.retrieve({}, options)
    unless account.id == run.account_id && balance.livemode == false
      raise Closed, "Compte Stripe ou mode sandbox différent du compte autorisé."
    end
    client
  end
end
