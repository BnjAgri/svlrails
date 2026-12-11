# One orchestrator for the public checkout and explicitly isolated rehearsals.
class CommercialCheckout
  class Invalid < StandardError; end
  class QuoteChanged < Invalid; end
  QUOTE_LIFETIME = 10.minutes
  EVIDENCE_LIFETIME = 1.minute

  if Rails.env.test?
    def self.for_test(**options)
      CommercialCheckoutAccess.test_only!
      new(**options)
    end
  end

  def self.for_public(session:, email:, attempt_token: nil)
    CommercialCheckoutAccess.public!
    attempt = CheckoutAttempt.for_session(session, submitted_token: attempt_token)
    new(session: session, email: email, attempt_token: attempt.token,
      settings: StripeCheckoutRequest::Settings.load(attempt_token: attempt.token))
  end

  def self.for_sandbox(sandbox:, **options)
    sandbox.verify!
    new(sandbox: sandbox, **options)
  end

  def initialize(session:, email:, settings:, fiscal: nil, parcels: Delivery::CartParcelProfiles.new,
    delivery_factory: nil, client: nil, sandbox: nil, attempt_token: nil)
    @sandbox = sandbox
    CommercialCheckoutAccess.rehearsal!(sandbox: @sandbox)
    unless settings.instance_of?(StripeCheckoutRequest::Settings) && settings.snapshot.fetch("livemode") == (!Rails.env.test? && !sandbox) &&
        parcels.instance_of?(Delivery::CartParcelProfiles)
      raise Invalid, "Configuration de paiement absente ou incorrecte."
    end
    @session, @email = session, email.to_s.strip.downcase
    @fiscal, @settings, @parcels = fiscal, settings, parcels
    @delivery_factory = delivery_factory || ->(profile) { Delivery::Preparation.build(configuration: profile.configuration) }
    @client = client
    @attempt_token = attempt_token
    @owner = CheckoutAttempt.session_digest(session)
  end
  private_class_method :new

  def delivery_preparation
    CommercialCheckoutAccess.rehearsal!(sandbox: @sandbox)
    delivery_context.fetch(:preparation)
  end

  def quote!(request:, token:, promotion_code: nil)
    quote_with_delivery(promotion_code) { delivery_evidence(request, token) }
  end

  def quote_for_pickup!(request:, reference:, promotion_code: nil)
    token = nil
    quote = quote_with_delivery(promotion_code) do
      context = delivery_context
      selection, token = context.fetch(:preparation).select_pickup(request, reference: reference, owner: @owner)
      checked_evidence(context, selection)
    end
    [ quote, token ]
  end

  def create!(quote_digest:, request:, token:, promotion_code: nil, terms_version: nil, customer: nil, save_address: false)
    CommercialCheckoutAccess.rehearsal!(sandbox: @sandbox)
    attempt = owned_attempt
    # An existing result is returned before delivery, catalogue or promotion reads.
    existing = attempt.with_lock { owned_result(attempt) }
    return existing if existing

    evidence = delivery_evidence(request, token)
    attempt.with_lock do
      return owned_result(attempt) if attempt.order_id
      unless attempt.commercial_quoted_at && attempt.commercial_quoted_at.between?(QUOTE_LIFETIME.ago, Time.current) &&
          attempt.commercial_quote_snapshot.is_a?(Hash)
        raise QuoteChanged, "Le devis a expiré. Confirmez un nouveau devis."
      end
      accepted = CommercialQuote.new(attempt.commercial_quote_snapshot)
      raise QuoteChanged, "Le devis accepté ne correspond pas à cette tentative." unless quote_digest == accepted.quote_digest
      promotion = find_promotion(promotion_code, lock: true)
      lines = locked_lines
      quote = calculate(lines, promotion, evidence)
      raise QuoteChanged, "Le devis a changé. Confirmez un nouveau devis." unless quote.quote_digest == accepted.quote_digest

      selection = evidence.fetch(:selection)
      address = selection.fetch("service")
      recipient = selection.fetch("recipient")
      contractual_attributes = terms_version ? SalesTerms.order_attributes(terms_version) : {}
      customer&.lock!
      owner = customer if !@sandbox && customer&.verified_checkout_email?(@email)
      order = Order.create!(quote.order_attributes.merge(contractual_attributes).merge(
        "user" => owner,
        "customer_email" => @email, "shipping_first_name" => recipient.fetch("first_name"),
        "shipping_last_name" => recipient.fetch("last_name"), "shipping_address" => address.fetch("street"),
        "shipping_postcode" => address.fetch("postcode"), "shipping_city" => address.fetch("city"),
        "delivery_snapshot" => quote.data.fetch("delivery").merge("checked_at" => selection.fetch("checked_at"))))
      products = Product.where(id: lines.map { |line| line.fetch("product_id") }).index_by(&:id)
      quote.item_attributes.each { |attrs| order.order_items.create!(attrs.merge("product" => products.fetch(attrs.fetch("product_id")))) }
      # Validates cross-table sums and Stripe eligibility without creating a generation
      # or taking an advisory lock inside this transaction.
      StripeCheckoutRequest.build(order: order, generation: 1, settings: @settings)
      PromotionReservations.new.reserve!(order_id: order.id, promotion_code_id: promotion.id) if promotion
      if owner && save_address
        profile_address = selection.fetch("search_address")
        owner.update!(address: profile_address.fetch("street"), postcode: profile_address.fetch("postcode"), city: profile_address.fetch("city"))
      end
      attempt.update!(order: order, customer_draft: nil, customer_draft_expires_at: nil)
      @sandbox&.attach!(order)
      order
    end
  end

  def prepare!
    stripe_service.prepare!
  end

  def pay!
    stripe_service.call
  end

  def cancel!
    CommercialCheckoutCancellation.new(order: result!, client: @client, sandbox: @sandbox).call
  end

  private

  def quote_with_delivery(promotion_code)
    CommercialCheckoutAccess.rehearsal!(sandbox: @sandbox)
    attempt = owned_attempt
    raise Invalid, "Cette tentative possède déjà une commande." if attempt.order_id
    draft_expires_at = attempt.customer_draft_expires_at
    evidence = yield
    attempt.with_lock do
      attempt.verify_session!(@owner)
      raise Invalid, "Cette tentative possède déjà une commande." if attempt.order_id
      promotion = find_promotion(promotion_code, lock: true)
      quote = calculate(locked_lines, promotion, evidence)
      if attempt.customer_draft_expires_at == draft_expires_at
        attempt.assign_attributes(customer_draft: nil, customer_draft_expires_at: nil)
      end
      attempt.update!(commercial_quote_snapshot: quote.data, commercial_quoted_at: Time.current)
      quote
    end
  end

  def owned_attempt
    CheckoutAttempt.for_session(@session, submitted_token: @attempt_token).tap { |attempt| attempt.verify_session!(@owner) }
  end

  def owned_result(attempt)
    attempt.verify_session!(@owner)
    order = attempt.order
    if order && (order.commercial_version.blank? || order.stripe_sandbox_run && !@sandbox)
      raise CheckoutAttempt::Invalid, "Invalid checkout attempt."
    end
    CommercialCheckoutAccess.live_order!(order) if order && !@sandbox && !Rails.env.test?
    order
  end

  def result!
    CommercialCheckoutAccess.rehearsal!(sandbox: @sandbox)
    attempt = owned_attempt
    attempt.with_lock { owned_result(attempt) } || raise(Invalid, "Commande absente.")
  end

  def stripe_service
    PrepareStripeCheckoutSession.new(order: result!, settings: @settings, client: @client, sandbox: @sandbox)
  end

  def cart
    # Preserve the raw encrypted session basket here: every requested reference
    # must pass validation, including a product removed from the catalogue.
    value = @session[:cart]
    unless value.is_a?(Hash) && value.any? && value.all? { |id, qty| id.is_a?(String) && id.match?(/\A[1-9]\d*\z/) && qty.is_a?(Integer) && qty.between?(1, CommercialMoney::MAX_CENTS) }
      raise Invalid, "Panier vide ou invalide."
    end
    value.deep_dup
  end

  def lines_for(products, quantities)
    unless products.size == quantities.size && products.all?(&:purchasable?)
      raise Invalid, "Un produit est indisponible. Modifiez votre panier."
    end
    products.map { |product| { "product_id" => product.id, "sku" => product.sku, "name" => product.name,
      "unit_price_cents" => product.price_cents, "quantity" => quantities.fetch(product.id.to_s),
      "net_weight_grams" => product.net_weight_grams, "shipping_weight_grams" => product.shipping_weight_grams } }
  end

  def locked_lines
    quantities = cart
    lines_for(Product.where(id: quantities.keys).order(:id).lock.to_a, quantities)
  end

  def delivery_evidence(request, token)
    context = delivery_context
    selection = context.fetch(:preparation).select(request, token: token, owner: @owner)
    checked_evidence(context, selection)
  end

  def checked_evidence(context, selection)
    profile = context.fetch(:profile)
    unless selection.dig("service", "contract_reference") == profile.configuration.profile_reference
      raise Invalid, "Le service ne correspond pas au profil colis validé."
    end
    { selection: selection, profile: profile, policy: context.fetch(:preparation).policy }
  end

  def delivery_context
    raise Invalid, "Transaction SQL interdite pendant la vérification livraison." if Order.connection.transaction_open?
    quantities = cart
    lines = lines_for(Product.where(id: quantities.keys).order(:id).to_a, quantities)
    profile = @parcels.for_lines!(lines)
    raise Invalid, "Fournisseur de livraison absent." unless @delivery_factory
    preparation = @delivery_factory.call(profile)
    { preparation: preparation, profile: profile }
  end

  def find_promotion(code, lock:)
    return if code.blank?
    normalized = code.is_a?(String) && code.strip.upcase
    promotion = (lock ? PromotionCode.lock : PromotionCode.all).find_by(code: normalized)
    raise Invalid, "Code promotionnel inconnu." unless promotion
    promotion
  end

  def calculate(lines, promotion, evidence)
    selection = evidence.fetch(:selection)
    checked_at = Time.iso8601(selection.fetch("checked_at"))
    unless checked_at.between?(EVIDENCE_LIFETIME.ago, Time.current) &&
        @parcels.for_lines!(lines).snapshot == evidence.fetch(:profile).snapshot
      raise Invalid, "Les preuves de livraison ont expiré ou le colis a changé."
    end
    service = selection.fetch("service")
    policy = evidence.fetch(:policy)
    fiscal = if lines.all? { |line| policy.configuration.dig("fiscal", "products").key?(line.fetch("sku")) }
      policy.fiscal_for(country_code: service.fetch("country_code"), department_code: service.fetch("department_code"))
    else
      @fiscal # Explicit test/sandbox products retain their injected fiscal contract.
    end
    quote = CalculateCommercialCheckout.new(lines: lines, policy: evidence.fetch(:policy),
      delivery: { mode: selection.fetch("mode"), country_code: service.fetch("country_code"),
        department_code: service.fetch("department_code"), relay_reference: selection.fetch("mode") == "relay" ? service.fetch("reference") : nil },
      fiscal: fiscal, payment_minimum_cents: @settings.snapshot.fetch("minimum_cents"), customer_email: @email,
      at: Time.current, promotion: promotion_input(promotion)).call
    CommercialQuote.new(quote.data.deep_merge("customer_email" => @email, "delivery" => {
      "selection" => selection.except("checked_at"), "parcel" => evidence.fetch(:profile).snapshot }))
  end

  def promotion_input(promotion)
    return unless promotion
    confirmed = promotion.redemptions
    blocking = promotion.reservations.blocking
    { active: promotion.active?, snapshot: promotion.commercial_snapshot,
      confirmed_uses: confirmed.count + blocking.count,
      customer_already_used: confirmed.exists?(customer_email: @email) || blocking.exists?(customer_email: @email) }
  end
end
