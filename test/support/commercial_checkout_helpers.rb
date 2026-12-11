require_relative "delivery_fakes"
require_relative "stripe_checkout_preparation_helpers"

module CommercialCheckoutHelpers
  include StripeCheckoutPreparationHelpers

  class CheckedResolver < DeliveryFakes::Resolver
    def resolve(**options)
      raise "Delivery network under SQL" if Order.connection.transaction_open?
      super
    end
  end

  class CheckedProvider < DeliveryFakes::Provider
    def verify(**options)
      raise "Delivery network under SQL" if Order.connection.transaction_open?
      super
    end
  end

  class Sessions < StripeCheckoutPreparationHelpers::RecordingSessions
    attr_reader :expirations
    attr_accessor :expired

    def initialize
      super
      @expirations = []
    end

    def expire(id, params, options)
      raise "Stripe network under SQL" if Order.connection.transaction_open?
      @expirations << [ id, params, options ]
      @expired = true
    end
  end

  def setup_commercial_checkout
    freeze_time
    @old_adapter = OrderMailDeliveryJob.queue_adapter
    OrderMailDeliveryJob.queue_adapter = :solid_queue
    @initial_jobs = SolidQueue::Job.pluck(:id)
    @products, @orders, @browser_sessions = [], [], []
    @product = Product.create!(name: "Produit fictif 21O-A", sku: "TEST-21OA-#{SecureRandom.hex(4)}",
      slug: "test-21oa-#{SecureRandom.hex(8)}", price_cents: 1750, active: true)
    @products << @product
    @request = Delivery::Request.new(DeliveryFakes.attributes)
    @resolver = CheckedResolver.new
    @relay = CheckedProvider.new
    @home = CheckedProvider.new(kind: "home")
    @browser = new_browser
    @parcels = parcel_registry
    @preparation = DeliveryFakes.preparation(resolver: @resolver, relay: @relay, home: @home)
    @sessions = Sessions.new
    @client = fake_client(@sessions)
    @sessions.on_create = lambda do |payload, _options|
      order = Order.find(payload.fetch("client_reference_id"))
      remote_session(order.stripe_checkout_attempts.order(:generation).last)
    end
    @sessions.on_retrieve = lambda do |id, *|
      attempt = StripeCheckoutAttempt.find_by!(stripe_session_id: id)
      remote_session(attempt, status: @sessions.expired ? "expired" : "open")
    end
    @promotion = PromotionCode.create!(code: "TEST21OA#{SecureRandom.hex(4).upcase}", fixed_amount_cents: 100,
      active: true, max_uses: 1, once_per_customer: true)
  end

  def new_browser
    session = { cart: {}, checkout_owner_token: SecureRandom.hex(32) }
    SessionCart.new(session).add(@product.id, 2)
    @browser_sessions << session
    session
  end

  def parcel_registry(quantity: 2, validation_state: "validated", diagnostics_only: false)
    config = Delivery::SendcloudConfiguration.new(shipping_option_code: "mondial_relay:synthetic",
      contract_mode: "sendcloud", weight_grams: "999", length_cm: "30", width_cm: "20", height_cm: "10",
      sender_street: "1 rue Fictive", sender_postcode: "84000", sender_city: "Ville de test",
      parcel_validation_reference: "SYNTHETIC-21OA-NOT-OPERATIONAL")
    @relay.overrides["contract_reference"] = config.profile_reference
    @home.overrides["contract_reference"] = config.profile_reference
    profile = Delivery::CartParcelProfiles::Profile.new(contents: { @product.sku => quantity }, configuration: config,
      reference: "SYNTHETIC-21OA", validation_state: validation_state, diagnostics_only: diagnostics_only)
    Delivery::CartParcelProfiles.new(profiles: [ profile ])
  end

  def checkout(browser = @browser, **options)
    rule = { rate_bps: 550, reference: "synthetic-only", validation_state: "pending_validation" }
    CommercialCheckout.for_test(**{ session: browser, email: "Guest@EXAMPLE.test", settings: stripe_settings,
      fiscal: { version: "test-21oa", reference: "synthetic-only", validation_state: "pending_validation",
        products: { @product.sku => rule }, shipping: rule.merge(classification: "synthetic-only") },
      parcels: @parcels, delivery_factory: ->(_profile) { @preparation }, client: @client }.merge(options))
  end

  def token(browser = @browser)
    @preparation.search(@request, owner: CheckoutAttempt.session_digest(browser)).fetch("choices").sole.fetch("selection_token")
  end

  def quote_and_create(promotion: false, browser: @browser)
    service = checkout(browser)
    selection = token(browser)
    code = promotion ? @promotion.code : nil
    quote = service.quote!(request: @request, token: selection, promotion_code: code)
    order = service.create!(quote_digest: quote.quote_digest, request: @request, token: selection, promotion_code: code)
    @orders << order
    order
  end

  def paid_event(attempt = @order.stripe_checkout_attempts.order(:generation).last, **overrides)
    session = remote_session(attempt, status: "complete", payment_status: "paid", payment_intent: "pi_#{attempt.id}").to_hash.stringify_keys
    session["metadata"] = attempt.request_payload.fetch("metadata").deep_dup
    session["object"] = "checkout.session"
    { "id" => "evt_#{attempt.id}", "type" => "checkout.session.completed", "livemode" => false,
      "data" => { "object" => session.merge(overrides.stringify_keys) } }
  end

  def webhook(event = paid_event)
    ProcessStripeWebhook.for_test(event).call
  end

  def cleanup_commercial_checkout
    # Include commands created by a worker or a failing assertion.
    tokens = @browser_sessions.map { |session| session[:checkout_cart_token] }
    attempts = CheckoutAttempt.where(token: tokens)
    ids = attempts.pluck(:order_id).compact
    SolidQueue::Job.where.not(id: @initial_jobs).destroy_all
    StripeCheckoutAttempt.where(order_id: ids).order(generation: :desc).each(&:delete)
    StripePaymentIncident.where(order_id: ids).delete_all
    PromotionReservation.where(order_id: ids).delete_all
    PromotionCodeRedemption.where(order_id: ids).delete_all
    attempts.delete_all
    OrderItem.where(order_id: ids).delete_all
    Order.where(id: ids).delete_all
    @promotion.destroy!
    @products.each(&:destroy!)
    OrderMailDeliveryJob.queue_adapter = @old_adapter
  end

  def broken_delivery
    Object.new.tap do |delivery|
      def delivery.deliver_later
        raise "Synthetic queue failure"
      end
    end
  end
end
