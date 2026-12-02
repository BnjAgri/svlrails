require "time"
require "uri"

# Simulation only. Every price, destination, fiscal rule and promotion state must
# be supplied by a trusted server caller. No database, clock, jobs or network.
class CalculateCommercialCheckout
  VERSION = "B10B-v1"

  class Invalid < StandardError
    attr_reader :code

    def initialize(code, message)
      @code = code
      super(message)
    end
  end

  def initialize(lines:, policy:, delivery:, fiscal:, payment_minimum_cents:, promotion: nil, at: nil, customer_email: nil)
    @input_lines = lines
    @policy = policy
    @input_delivery = delivery
    @input_fiscal = fiscal
    @payment_minimum_cents = payment_minimum_cents
    @input_promotion = promotion
    @at = at
    @customer_email = customer_email
  end

  def call
    validate_policy!
    lines = validated_lines
    fiscal = validated_fiscal(lines)
    subtotal = CommercialMoney.cents!(lines.sum { |line| line.fetch("gross_cents") })
    lines.each do |line|
      line["quantity_discount_cents"] = Product.quantity_discount_cents(
        sku: line.fetch("sku"), quantity: line.fetch("quantity"), unit_price_cents: line.fetch("unit_price_cents"))
    end
    quantity_discount = lines.sum { |line| line.fetch("quantity_discount_cents") }
    products_before_code = subtotal - quantity_discount
    promotion = validated_promotion(products_before_code)
    promotion_discount = promotion ? CommercialMoney.discount_cents(subtotal_cents: products_before_code,
      discount_percent: promotion.fetch("discount_percent"), fixed_amount_cents: promotion.fetch("fixed_amount_cents")) : 0
    # Freeze the code's calculation basis for reservation, without rereading prices.
    promotion["quantity_discount_cents"] = quantity_discount if promotion && quantity_discount.positive?
    discount = quantity_discount + promotion_discount
    allocate_discount!(lines, products_before_code, promotion_discount)
    lines.each { |line| apply_tax!(line, line.fetch("net_cents"), fiscal.fetch("products").fetch(line.fetch("sku"))) }
    delivery = calculated_delivery(lines, subtotal - discount, fiscal.fetch("shipping"))
    total = CommercialMoney.cents!(subtotal - discount + delivery.fetch("net_cents"))
    breakdown = tax_breakdown(lines, delivery)

    CommercialQuote.new("algorithm_version" => VERSION, "currency" => "EUR", "simulation" => true,
      "policy" => @policy.configuration, "fiscal" => fiscal, "promotion" => promotion,
      "lines" => lines, "delivery" => delivery, "tax_breakdown" => breakdown,
      "totals" => { "subtotal_cents" => subtotal, "discount_cents" => discount,
        "quantity_discount_cents" => quantity_discount, "promotion_discount_cents" => promotion_discount,
        "products_after_discount_cents" => subtotal - discount, "shipping_cents" => delivery.fetch("net_cents"),
        "total_cents" => total, "total_excl_tax_cents" => breakdown.sum { |group| group.fetch("total_excl_tax_cents") },
        "tax_cents" => breakdown.sum { |group| group.fetch("tax_cents") } },
      "payment" => payment_information(total))
  rescue CommercialPolicy::DestinationNotAllowed => error
    raise Invalid.new(:destination_not_allowed, error.message)
  rescue CommercialPolicy::InvalidConfiguration => error
    raise Invalid.new(:invalid_policy, error.message)
  rescue ArgumentError, KeyError, TypeError => error
    raise Invalid.new(:invalid_input, error.message)
  end

  private

  def reject!(code, message)
    raise Invalid.new(code, message)
  end

  def hash!(value)
    reject!(:invalid_input, "Objet commercial requis.") unless value.is_a?(Hash)
    keys = value.keys
    unless keys.all? { |key| key.is_a?(String) || key.is_a?(Symbol) } && keys.map(&:to_s).uniq.size == keys.size
      reject!(:invalid_input, "Clés commerciales ambiguës.")
    end
    value.transform_keys(&:to_s)
  end

  def text!(value)
    reject!(:invalid_input, "Référence textuelle non vide requise.") unless value.is_a?(String) && value.strip.present?
    value
  end

  def validate_policy!
    unless @policy.instance_of?(CommercialPolicy)
      reject!(:invalid_policy, "Politique de livraison versionnée absente ou incohérente.")
    end
    # Revalidate the supplied immutable configuration. Never load a global policy
    # or activate the real checkout as a fallback.
    CommercialPolicy.new(@policy.configuration)
    rules = @policy.configuration.fetch("promotions")
    unless rules.fetch("maximum_per_order") == 1 && rules.fetch("apply_to_shipping") == false &&
        rules.fetch("minimum_basis") == "products_before_discount" && rules.fetch("relay_threshold_basis") == "products_after_discount"
      reject!(:invalid_policy, "Politique promotionnelle incompatible avec 21K.")
    end
  end

  def validated_lines
    reject!(:invalid_lines, "Le panier commercial doit contenir des lignes.") unless @input_lines.is_a?(Array) && @input_lines.any?
    lines = @input_lines.map do |input|
      line = hash!(input)
      id, quantity = line.values_at("product_id", "quantity")
      unless id.is_a?(Integer) && id.between?(1, 9_223_372_036_854_775_807) &&
          quantity.is_a?(Integer) && quantity.between?(1, CommercialMoney::MAX_CENTS)
        reject!(:invalid_lines, "Identifiant et quantité entiers positifs requis.")
      end
      unit = CommercialMoney.cents!(line.fetch("unit_price_cents"))
      { "product_id" => id, "sku" => text!(line.fetch("sku")), "name" => text!(line.fetch("name")),
        "quantity" => quantity, "unit_price_cents" => unit, "gross_cents" => CommercialMoney.cents!(unit * quantity) }
    end
    unless lines.map { |line| line.fetch("product_id") }.uniq.size == lines.size && lines.map { |line| line.fetch("sku") }.uniq.size == lines.size
      reject!(:invalid_lines, "Une seule ligne par produit et SKU est admise.")
    end
    lines.sort_by { |line| line.fetch("product_id") }
  end

  def tax_rule(input, shipping: false)
    rule = hash!(input)
    rate = rule.fetch("rate_bps")
    CommercialMoney.excluding_tax_cents(0, rate)
    unless %w[pending_validation validated].include?(rule.fetch("validation_state"))
      reject!(:invalid_fiscal, "État de validation fiscale requis.")
    end
    normalized = { "rate_bps" => rate, "reference" => text!(rule.fetch("reference")), "validation_state" => rule.fetch("validation_state") }
    normalized["classification"] = text!(rule.fetch("classification")) if shipping
    normalized
  end

  def validated_fiscal(lines)
    input = hash!(@input_fiscal)
    products = hash!(input.fetch("products"))
    used = lines.to_h { |line| [ line.fetch("sku"), tax_rule(products.fetch(line.fetch("sku"))) ] }
    state = input.fetch("validation_state")
    unless %w[pending_validation validated].include?(state)
      reject!(:invalid_fiscal, "État de validation fiscale requis.")
    end
    shipping = tax_rule(input.fetch("shipping"), shipping: true)
    if state == "validated" && (used.values + [ shipping ]).any? { |rule| rule.fetch("validation_state") != "validated" }
      reject!(:invalid_fiscal, "Validation fiscale globale contradictoire.")
    end
    { "version" => text!(input.fetch("version")), "reference" => text!(input.fetch("reference")),
      "validation_state" => state, "products" => used, "shipping" => shipping,
      "rounding" => "half_up_per_net_commercial_line" }
  rescue ArgumentError, KeyError, Invalid => error
    raise Invalid.new(:invalid_fiscal, "Configuration fiscale absente ou incohérente : #{error.message}")
  end

  def validated_promotion(subtotal)
    return unless @input_promotion
    input = hash!(@input_promotion)
    terms = hash!(input.fetch("snapshot"))
    unless input.fetch("active") == true
      reject!(:inactive_code, "Ce code promotionnel est désactivé.")
    end
    unless @at.is_a?(Time) || @at.is_a?(ActiveSupport::TimeWithZone)
      reject!(:invalid_promotion, "Instant serveur explicite requis pour vérifier la promotion.")
    end
    code = terms.fetch("code")
    unless code.is_a?(String) && code.match?(/\A[A-Z0-9][A-Z0-9_-]{0,63}\z/) && terms.fetch("currency") == "EUR"
      reject!(:invalid_promotion, "Code normalisé et devise EUR requis.")
    end
    start_at = terms.fetch("starts_at") && Time.iso8601(terms.fetch("starts_at"))
    end_at = terms.fetch("ends_at") && Time.iso8601(terms.fetch("ends_at"))
    reject!(:invalid_promotion, "Période de promotion incohérente.") if start_at && end_at && end_at <= start_at
    reject!(:not_started, "Ce code promotionnel n’est pas encore valide.") if start_at && @at < start_at
    reject!(:expired, "Ce code promotionnel a expiré.") if end_at && @at >= end_at
    percent, fixed = terms.values_at("discount_percent", "fixed_amount_cents")
    # Validate the exclusive discount choice even on a zero-value basket.
    CommercialMoney.discount_cents(subtotal_cents: subtotal, discount_percent: percent, fixed_amount_cents: fixed)
    minimum = terms.fetch("minimum_subtotal_cents")
    CommercialMoney.cents!(minimum) unless minimum.nil?
    reject!(:insufficient_subtotal, "Le montant des produits est insuffisant pour ce code.") if minimum && subtotal < minimum
    quota = terms.fetch("max_uses")
    if quota
      CommercialMoney.cents!(quota)
      used = input.fetch("confirmed_uses")
      unless quota > 0 && used.is_a?(Integer) && used >= 0
        reject!(:invalid_promotion, "Quota et compteur serveur invalides.")
      end
      reject!(:quota_reached, "Le nombre maximal d’utilisations de ce code est atteint.") if used >= quota
    end
    once = terms.fetch("once_per_customer")
    reject!(:invalid_promotion, "Limitation client booléenne requise.") unless [ true, false ].include?(once)
    normalized_email = @customer_email.to_s.strip.downcase if once
    if once
      reject!(:customer_required, "Une adresse email valide est nécessaire pour ce code.") unless normalized_email.match?(URI::MailTo::EMAIL_REGEXP)
      already_used = input.fetch("customer_already_used")
      reject!(:invalid_promotion, "État d’utilisation client requis.") unless [ true, false ].include?(already_used)
      reject!(:already_used, "Ce code a déjà été utilisé pour cette adresse email.") if already_used
    end
    { "code" => code, "currency" => "EUR", "discount_percent" => percent && CommercialMoney.percentage!(percent).to_s("F"),
      "fixed_amount_cents" => fixed, "minimum_subtotal_cents" => minimum, "max_uses" => quota, "once_per_customer" => once,
      "starts_at" => start_at&.utc&.iso8601(6), "ends_at" => end_at&.utc&.iso8601(6), "customer_email" => normalized_email }
  rescue ArgumentError, KeyError => error
    raise Invalid.new(:invalid_promotion, "Conditions promotionnelles absentes ou incohérentes : #{error.message}")
  end

  def allocate_discount!(lines, subtotal, discount)
    shares = lines.map do |line|
      quantity_discount = line.fetch("quantity_discount_cents")
      floor, remainder = subtotal.zero? ? [ 0, 0 ] : (discount * (line.fetch("gross_cents") - quantity_discount)).divmod(subtotal)
      line["discount_cents"] = quantity_discount + floor
      [ line, remainder ]
    end
    remaining = discount - lines.sum { |line| line.fetch("discount_cents") - line.fetch("quantity_discount_cents") }
    shares.sort_by { |line, remainder| [ -remainder, line.fetch("product_id") ] }.first(remaining).each do |line, _remainder|
      line["discount_cents"] += 1
    end
    lines.each { |line| line["net_cents"] = line.fetch("gross_cents") - line.fetch("discount_cents") }
  end

  def apply_tax!(component, net, rule)
    component["tax_rate_bps"] = rule.fetch("rate_bps")
    component["total_excl_tax_cents"] = CommercialMoney.excluding_tax_cents(net, rule.fetch("rate_bps"))
    component["tax_cents"] = net - component.fetch("total_excl_tax_cents")
  end

  def calculated_delivery(lines, net_products, fiscal_rule)
    input = hash!(@input_delivery)
    mode = input.fetch("mode")
    reject!(:unavailable_delivery_mode, "Mode de livraison indisponible.") unless @policy.configuration.fetch("delivery").key?(mode)
    country, department = input.values_at("country_code", "department_code")
    price = @policy.preview_shipping_cents(mode: mode, products_after_discount_cents: net_products,
      country_code: country, department_code: department)
    loyalty_order = lines.one? && Product.paillettes_loyalty_lot?(sku: lines.first.fetch("sku"), quantity: lines.first.fetch("quantity"))
    price = 0 if loyalty_order
    relay_reference = input["relay_reference"]
    if mode == "home" && relay_reference
      reject!(:invalid_delivery, "Une livraison à domicile ne peut pas comporter de référence relais.")
    end
    text!(relay_reference) if relay_reference
    result = { "mode" => mode, "country_code" => country, "department_code" => department,
      "zone" => @policy.zone_for(country_code: country, department_code: department), "relay_reference" => relay_reference,
      "policy_version" => @policy.version, "financial_conditions" => @policy.configuration.fetch("delivery").fetch(mode),
      "zone_conditions" => @policy.configuration.dig("geography", "zones", @policy.zone_for(country_code: country, department_code: department)),
      "net_cents" => CommercialMoney.cents!(price) }
    result["shipping_offer"] = "paillettes_loyalty_lot" if loyalty_order
    apply_tax!(result, price, fiscal_rule)
    result
  end

  def tax_breakdown(lines, delivery)
    (lines + [ delivery ]).group_by { |component| component.fetch("tax_rate_bps") }.sort.map do |rate, components|
      { "tax_rate_bps" => rate, "net_cents" => components.sum { |component| component.fetch("net_cents") },
        "total_excl_tax_cents" => components.sum { |component| component.fetch("total_excl_tax_cents") },
        "tax_cents" => components.sum { |component| component.fetch("tax_cents") } }
    end
  end

  def payment_information(total)
    CommercialMoney.cents!(@payment_minimum_cents)
    reject!(:invalid_payment_minimum, "Minimum de paiement strictement positif requis.") unless @payment_minimum_cents > 0
    status = if total.zero?
      "zero_total"
    elsif total < @payment_minimum_cents
      "below_minimum"
    else
      "eligible_amount"
    end
    { "minimum_cents" => @payment_minimum_cents, "amount_status" => status, "checkout_enabled" => false }
  end
end
