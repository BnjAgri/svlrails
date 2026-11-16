require "minitest/mock"
require_relative "sendcloud_http_fakes"
require_relative "stripe_checkout_preparation_helpers"

# Exercises the production factories with synthetic keys, local PostgreSQL and
# transport doubles. No controller override, for_test factory or real provider.
module CommercialCheckoutLive
  include SendcloudHttpFakes
  include StripeCheckoutPreparationHelpers

  class Sessions < StripeCheckoutPreparationHelpers::RecordingSessions
    attr_reader :expirations
    attr_accessor :expired

    def initialize
      super
      @expirations = []
    end

    def expire(id, params, options)
      raise "Stripe under SQL transaction" if Order.connection.transaction_open?
      @expirations << [ id, params, options ]
      @expired = true
    end
  end

  def setup_live_checkout
    freeze_time
    # Load environment-scoped test interfaces before simulating production.
    CommercialCheckout.name
    ProcessStripeWebhook.name
    @initial_attempts = CheckoutAttempt.pluck(:id)
    @initial_jobs = SolidQueue::Job.pluck(:id)
    @old_adapter = OrderMailDeliveryJob.queue_adapter
    OrderMailDeliveryJob.queue_adapter = :solid_queue
    @product = Product.create!(name: "Pot fictif recette 22E2-A", sku: "SVL-PAIL-P250",
      slug: "live-double-#{SecureRandom.hex(6)}", price_cents: 3950, active: true,
      packaging_type: "Pot", net_weight_grams: 250, shipping_weight_grams: 300)
    @promotion = PromotionCode.create!(code: "LIVEFAKE#{SecureRandom.hex(4).upcase}", fixed_amount_cents: 100,
      active: true, max_uses: 3, once_per_customer: true)
    @department = "84"
    configure_http_fakes(shipping_option_code: Delivery::SendcloudConfiguration::RELAY_OPTION,
      contract_mode: "sendcloud", contract_id: nil)
    @contract.merge!("type" => "broker", "state" => "validating")
    @guest = @request.attributes.symbolize_keys.merge(email: "recette22e2a@example.test", promotion_code: "")
    @handlers[[ "GET", "data.geopf.fr", "/geocodage/search" ]] = lambda do |http|
      query = URI.decode_www_form(http.uri.query).to_h.fetch("q")
      geo = geocoded(query.start_with?("2 ") ? "2 rue Fictive" : "1 rue Fictive", department: @department)
      geo.fetch("features").sole.fetch("properties")["postcode"] = @guest.fetch(:postcode)
      Response.new(geo)
    end
    @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/shipping-options" ]] = lambda do |http|
      body = JSON.parse(http.body)
      home = body.fetch("shipping_option_code") == Delivery::SendcloudConfiguration::HOME_OPTION
      Response.new("data" => [ @option.merge("code" => body.fetch("shipping_option_code"),
        "requirements" => { "is_service_point_required" => !home, "fields" => [ "to_email" ] },
        "functionalities" => { "direct_contract_only" => false, "returns" => false,
          "last_mile" => home ? "home_delivery" : (@point["general_shop_type"] == "locker" ? "locker" : "service_point") },
        "max_dimensions" => { "length" => "64", "width" => "40", "height" => "38", "unit" => "cm" }) ])
    end
    @sessions = Sessions.new
    @client = fake_client(@sessions)
    @client_constructions = 0
    @sessions.on_create = lambda do |payload, *|
      attempt = StripeCheckoutAttempt.where(order_id: payload.fetch("client_reference_id")).order(:generation).last
      remote_session(attempt, id: "cs_live_synthetic#{attempt.id}", livemode: true)
    end
    @sessions.on_retrieve = lambda do |id, *|
      attempt = StripeCheckoutAttempt.find_by!(stripe_session_id: id)
      remote_session(attempt, livemode: true, status: @sessions.expired ? "expired" : "open")
    end
    @stripe_config = Rails.application.config.x.stripe
    @previous_stripe = %i[secret_key publishable_key webhook_secret].to_h { |key| [ key, @stripe_config.public_send(key) ] }
    @stripe_config.secret_key = "rk_live_synthetic#{SecureRandom.hex(12)}"
    @stripe_config.publishable_key = "pk_live_synthetic#{SecureRandom.hex(12)}"
    @stripe_config.webhook_secret = "whsec_synthetic#{SecureRandom.hex(12)}"
    @environment = {
      "COMMERCIAL_CHECKOUT_ENABLED" => "true",
      "COMMERCIAL_CHECKOUT_DATABASE" => Order.connection.select_value("SELECT current_database()"),
      "APP_HOST" => "www.spiruline-ventoux-luberon.fr",
      "STRIPE_ACCOUNT_ID" => "acct_synthetic22e2a",
      "STRIPE_LIVE_CONFIGURATION_REFERENCE" => "SYNTHETIC-22E2-A-NOT-AN-AUTHORIZATION",
      "STRIPE_MINIMUM_CENTS" => "50", "STRIPE_API_VERSION" => "2026-08-26.dahlia",
      "STRIPE_PAYMENT_METHOD_TYPES" => "card,sepa_debit",
      "SVL_STRIPE_SANDBOX" => nil, "SVL_STRIPE_SANDBOX_ACCOUNT" => nil
    }
    @previous_environment = @environment.to_h { |key, _| [ key, ENV[key] ] }
    @environment.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
  end

  def cleanup_live_checkout
    attempts = CheckoutAttempt.where.not(id: @initial_attempts)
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
    @product.destroy!
    OrderMailDeliveryJob.queue_adapter = @old_adapter
    @previous_stripe.each { |key, value| @stripe_config.public_send("#{key}=", value) }
    @previous_environment.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
  end

  def live_checkout
    original_http = Delivery::HttpJson.method(:new)
    original_connection = Net::HTTP.method(:new)
    local_connections = lambda do |host, *args|
      flunk "Real provider network forbidden" unless %w[localhost 127.0.0.1 ::1].include?(host)
      original_connection.call(host, *args)
    end
    http_factory = ->(service:, authorization: nil) { original_http.call(service: service, authorization: authorization, http_factory: @factory) }
    stripe_factory = lambda do |key|
      assert_equal @stripe_config.secret_key, key
      @client_constructions += 1
      @client
    end
    Rails.stub(:env, ActiveSupport::EnvironmentInquirer.new("production")) do
      Net::HTTP.stub(:new, local_connections) do
        Stripe::StripeClient.stub(:new, stripe_factory) do
          Delivery::SendcloudConfiguration.stub(:load, -> { @configuration }) do
            Delivery::HttpJson.stub(:new, http_factory) { yield }
          end
        end
      end
    end
  end

  def accept_live_quote(quantity: 2, promotion: false, mode: "relay", department: "84", locker: false)
    @department = department
    @guest[:mode] = mode
    @guest[:postcode] = department.start_with?("2") ? (department == "2A" ? "20000" : "20200") : "84000"
    @guest[:promotion_code] = promotion ? @promotion.code : ""
    @point["general_shop_type"] = locker ? "locker" : "servicepoint"
    post cart_items_path, params: { product_id: @product.id, quantity: quantity }
    post search_commercial_checkout_path, params: { guest: @guest }
    assert_response :success
    @token = css_select("button[name=selection_token]").sole["value"]
    post quote_commercial_checkout_path, params: { guest: @guest, selection_token: @token }
    assert_response :success
    @digest = css_select("input[name=quote_digest]").sole["value"]
    @attempt_token = css_select("input[name=attempt_token]").sole["value"]
    post confirm_commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_digest: @digest }
    assert_response :success
  end

  def create_live_order
    post commercial_checkout_path, params: { guest: @guest, selection_token: @token,
      quote_digest: @digest, attempt_token: @attempt_token, livemode: false, status: "paid", total_cents: 1,
      terms_accepted: "1", terms_version: SalesTerms::VERSION }
    assert_response :see_other
    @order = CheckoutAttempt.find_by!(token: @attempt_token).order
  end

  def emit_live_payment
    post payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
    assert_redirected_to "https://checkout.stripe.com/c/pay/test"
  end

  def live_event(attempt = @order.stripe_checkout_attempts.order(:generation).last)
    object = remote_session(attempt, livemode: true, status: "complete", payment_status: "paid",
      payment_intent: "pi_synthetic#{attempt.id}").to_hash.deep_stringify_keys.merge("object" => "checkout.session")
    { "id" => "evt_synthetic#{attempt.id}", "type" => "checkout.session.completed", "livemode" => true, "data" => { "object" => object } }
  end

  def signed_live_request(event, signature: true, transport: self)
    payload = event.to_json
    timestamp = Time.current
    digest = Stripe::Webhook::Signature.compute_signature(timestamp, payload, @stripe_config.webhook_secret)
    header = Stripe::Webhook::Signature.generate_header(timestamp, digest)
    transport.post stripe_webhook_path, params: payload,
      headers: { "CONTENT_TYPE" => "application/json", "HTTP_STRIPE_SIGNATURE" => signature ? header : "invalid" }
  end
end
