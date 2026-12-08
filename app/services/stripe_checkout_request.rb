require "uri"
require "digest"
require "json"

# Builds from persisted commercial snapshots only. Never reads Product or a code.
class StripeCheckoutRequest
  VERSION = "21N-v1"
  LOCALE = "fr"

  class Invalid < StandardError
    attr_reader :code

    def initialize(code)
      @code = code
      super("Stripe Checkout preparation: #{code}")
    end
  end

  # Configuration verification is an operator attestation, separate from opening
  # sales. Key prefixes cannot establish account ownership or webhook provenance.
  class Settings
    attr_reader :snapshot

    def self.load(attempt_token: nil)
      config = Rails.application.config.x.stripe
      host = ENV["APP_HOST"].to_s
      account = ENV["STRIPE_ACCOUNT_ID"].to_s
      methods = ENV["STRIPE_PAYMENT_METHOD_TYPES"].to_s.split(",")
      unless config.secret_key.to_s.match?(/\A(?:sk|rk)_live_[A-Za-z0-9]+\z/) &&
          config.publishable_key.to_s.match?(/\Apk_live_[A-Za-z0-9]+\z/) &&
          config.webhook_secret.to_s.match?(/\Awhsec_[A-Za-z0-9]+\z/) &&
          host.match?(/\A[a-z0-9]+(?:[.-][a-z0-9]+)*\.[a-z]{2,}\z/i) &&
          account.match?(/\Aacct_[A-Za-z0-9]+\z/) && methods.any? && methods.uniq == methods &&
          (methods - %w[card sepa_debit]).empty? && ENV["STRIPE_LIVE_CONFIGURATION_REFERENCE"].present?
        raise Invalid, :unverified_configuration
      end
      query = attempt_token ? "#{URI.encode_www_form(attempt_token: attempt_token)}&" : ""
      url = "https://#{host}/commande/status?#{query}"
      new(success_url: "#{url}return=success&session_id={CHECKOUT_SESSION_ID}", cancel_url: "#{url}return=cancel",
        minimum_cents: Integer(ENV["STRIPE_MINIMUM_CENTS"].to_s, exception: false),
        api_version: ENV["STRIPE_API_VERSION"], livemode: true, verified: true,
        reference: ENV["STRIPE_LIVE_CONFIGURATION_REFERENCE"], account_id: account, payment_method_types: methods)
    end

    def self.verify_live!(settings, order:)
      unless settings.instance_of?(self) && order.checkout_attempt &&
          settings.snapshot == load(attempt_token: order.checkout_attempt.token).snapshot
        raise Invalid, :unverified_configuration
      end
    end

    def self.client(settings:, order:)
      CommercialCheckoutAccess.public!
      verify_live!(settings, order: order)
      Stripe::StripeClient.new(Rails.application.config.x.stripe.secret_key)
    end

    def initialize(success_url:, cancel_url:, minimum_cents:, api_version:, livemode:, verified:, reference:,
      account_id: nil, payment_method_types: nil)
      unless verified == true && reference.is_a?(String) && reference.present? &&
          minimum_cents.is_a?(Integer) && minimum_cents.between?(1, CommercialMoney::MAX_CENTS) &&
          api_version.is_a?(String) && api_version.match?(/\A\d{4}-\d{2}-\d{2}(\.[a-z]+)?\z/) &&
          [ true, false ].include?(livemode)
        raise Invalid, :unverified_configuration
      end
      [ success_url, cancel_url ].each do |url|
        uri = url.is_a?(String) ? URI.parse(url.gsub("{CHECKOUT_SESSION_ID}", "session")) : nil
        unless uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil? && uri.fragment.nil?
          raise Invalid, :invalid_return_url
        end
      end
      data = {
        "success_url" => success_url, "cancel_url" => cancel_url, "minimum_cents" => minimum_cents,
        "api_version" => api_version, "livemode" => livemode, "verified" => true, "reference" => reference }
      if livemode
        unless account_id.to_s.match?(/\Aacct_[A-Za-z0-9]+\z/) && payment_method_types.is_a?(Array) &&
            payment_method_types.any? && payment_method_types.uniq == payment_method_types &&
            (payment_method_types - %w[card sepa_debit]).empty?
          raise Invalid, :unverified_configuration
        end
        data.merge!("account_id" => account_id, "payment_method_types" => payment_method_types)
      elsif payment_method_types
        raise Invalid, :unverified_configuration unless payment_method_types == [ "card" ]
        data["payment_method_types"] = payment_method_types
      end
      @snapshot = CommercialQuote.deep_freeze(CommercialQuote.canonical(data))
      freeze
    rescue URI::InvalidURIError
      raise Invalid, :invalid_return_url
    end
  end

  def self.digest(payload)
    Digest::SHA256.hexdigest(JSON.generate(CommercialQuote.canonical(payload)))
  end

  def self.build(order:, generation:, settings:)
    raise Invalid, :unverified_configuration unless settings.instance_of?(Settings)
    raise Invalid, :legacy_contract unless order.commercial_version.present? && order.currency == "EUR"
    raise Invalid, :invalid_contract unless order.valid?
    raise Invalid, :zero_total if order.total_cents.zero?
    raise Invalid, :below_minimum if order.total_cents < settings.snapshot.fetch("minimum_cents")

    items = order.order_items.order(:product_id).to_a
    raise Invalid, :invalid_contract if items.empty?
    lines = items.flat_map { |item| stripe_lines(item) }
    unless items.sum { |item| item.unit_price_cents * item.quantity } == order.subtotal_cents &&
        items.sum(&:discount_cents) == order.discount_cents
      raise Invalid, :invalid_contract
    end
    # Checkout payment mode supports at most 100 technical line items.
    raise Invalid, :too_many_lines if lines.size > 100
    delivery = order.delivery_snapshot
    raise Invalid, :invalid_delivery unless %w[relay home].include?(delivery["mode"]) && delivery["net_cents"] == order.shipping_cents
    metadata = { "order_id" => order.id.to_s, "payment_generation" => generation.to_s, "quote_digest" => order.quote_digest }
    payload = {
      "mode" => "payment", "currency" => "eur", "locale" => LOCALE, "customer_email" => order.customer_email,
      "client_reference_id" => order.id.to_s, "metadata" => metadata,
      "payment_intent_data" => { "metadata" => metadata.deep_dup }, "line_items" => lines,
      "custom_text" => { "submit" => { "message" => "Nous avons bien reçu votre commande n°#{order.id}. Votre paiement reste à effectuer." } },
      "automatic_tax" => { "enabled" => false }, "allow_promotion_codes" => false,
      "adaptive_pricing" => { "enabled" => false },
      "after_expiration" => { "recovery" => { "enabled" => false } },
      "shipping_options" => [ { "shipping_rate_data" => {
        "type" => "fixed_amount", "fixed_amount" => { "amount" => order.shipping_cents, "currency" => "eur" },
        "display_name" => delivery["mode"] == "relay" ? "Livraison en relais" : "Livraison à domicile",
        "tax_behavior" => "inclusive"
      } } ],
      "success_url" => settings.snapshot.fetch("success_url"), "cancel_url" => settings.snapshot.fetch("cancel_url")
    }
    if settings.snapshot.key?("payment_method_types")
      payload["payment_method_types"] = settings.snapshot.fetch("payment_method_types")
    end
    validate_total!(payload, order.total_cents)
    CommercialQuote.deep_freeze({ request_payload: CommercialQuote.canonical(payload), request_digest: digest(payload),
      quote_digest: order.quote_digest, total_cents: order.total_cents, currency: "EUR",
      builder_version: VERSION, api_version: settings.snapshot.fetch("api_version"), configuration_snapshot: settings.snapshot })
  end

  def self.successor(previous)
    payload = previous.request_payload.deep_dup
    payload["locale"] = LOCALE
    generation = (previous.generation + 1).to_s
    payload.fetch("metadata")["payment_generation"] = generation
    payload.fetch("payment_intent_data").fetch("metadata")["payment_generation"] = generation
    previous.attributes.symbolize_keys.slice(:quote_digest, :total_cents, :currency, :builder_version,
      :api_version, :configuration_snapshot).merge(request_payload: payload, request_digest: digest(payload))
  end

  def self.verify!(attempt, order)
    payload = attempt.request_payload
    unless digest(payload) == attempt.request_digest && attempt.quote_digest == order.quote_digest &&
        attempt.total_cents == order.total_cents && attempt.currency == order.currency &&
        payload.fetch("client_reference_id") == order.id.to_s &&
        payload.fetch("metadata") == { "order_id" => order.id.to_s, "payment_generation" => attempt.generation.to_s, "quote_digest" => order.quote_digest } &&
        payload.fetch("payment_intent_data").fetch("metadata") == payload.fetch("metadata")
      raise Invalid, :request_mismatch
    end
    raise Invalid, :below_minimum if attempt.total_cents < attempt.configuration_snapshot.fetch("minimum_cents")
    configuration = attempt.configuration_snapshot
    if configuration.fetch("livemode") &&
        !(configuration["verified"] == true && configuration["account_id"].to_s.match?(/\Aacct_[A-Za-z0-9]+\z/))
      raise Invalid, :unverified_configuration
    end
    if (configuration.fetch("livemode") || configuration.key?("payment_method_types")) &&
        payload["payment_method_types"] != configuration.fetch("payment_method_types")
      raise Invalid, :unverified_configuration
    end
    validate_total!(payload, attempt.total_cents)
    true
  rescue KeyError, TypeError, ArgumentError, NoMethodError
    raise Invalid, :invalid_request
  end

  def self.validate_total!(payload, expected)
    lines = payload.fetch("line_items")
    unless payload.fetch("mode") == "payment" && payload.fetch("currency") == "eur" &&
        payload.fetch("automatic_tax") == { "enabled" => false } && payload.fetch("allow_promotion_codes") == false &&
        payload.fetch("adaptive_pricing") == { "enabled" => false } &&
        payload.fetch("after_expiration") == { "recovery" => { "enabled" => false } } &&
        !payload.key?("discounts") && lines.is_a?(Array) && lines.any? && lines.size <= 100
      raise Invalid, :invalid_request
    end
    sum = lines.sum do |line|
      price = line.fetch("price_data")
      quantity = line.fetch("quantity")
      amount = price.fetch("unit_amount")
      unless quantity.is_a?(Integer) && quantity > 0 && amount.is_a?(Integer) && amount >= 0 &&
          price.fetch("currency") == "eur" && price.fetch("tax_behavior") == "inclusive" &&
          !line.key?("adjustable_quantity") && !line.key?("tax_rates")
        raise Invalid, :invalid_request
      end
      quantity * amount
    end
    options = payload.fetch("shipping_options")
    raise Invalid, :invalid_delivery unless options.is_a?(Array) && options.size == 1
    rate = options.sole.fetch("shipping_rate_data")
    shipping = rate.fetch("fixed_amount")
    unless rate.fetch("type") == "fixed_amount" && rate.fetch("tax_behavior") == "inclusive" &&
        shipping.fetch("currency") == "eur" && shipping.fetch("amount").is_a?(Integer) && shipping.fetch("amount") >= 0 &&
        sum + shipping.fetch("amount") == expected
      raise Invalid, :total_mismatch
    end
  end

  def self.stripe_lines(item)
    gross = item.unit_price_cents * item.quantity
    unless item.quantity.is_a?(Integer) && item.quantity > 0 && item.product_name.present? && item.product_sku.present? &&
        [ item.unit_price_cents, item.discount_cents, item.total_excl_tax_cents, item.tax_cents ].all? { |value| value.is_a?(Integer) && value.between?(0, CommercialMoney::MAX_CENTS) } &&
        gross <= CommercialMoney::MAX_CENTS && item.discount_cents <= gross && item.total_excl_tax_cents + item.tax_cents == gross - item.discount_cents
      raise Invalid, :invalid_line_snapshot
    end
    unit, remainder = (gross - item.discount_cents).divmod(item.quantity)
    [ [ item.quantity - remainder, unit ], [ remainder, unit + 1 ] ].filter_map do |quantity, amount|
      next if quantity.zero?
      { "quantity" => quantity, "price_data" => { "currency" => "eur", "unit_amount" => amount, "tax_behavior" => "inclusive",
        "product_data" => { "name" => item.product_name, "metadata" => { "order_item_id" => item.id.to_s, "sku" => item.product_sku } } } }
    end
  end
  private_class_method :stripe_lines
end
