require "yaml"

# Shared preparatory tariffs and territorial fiscal parameters; publication stays closed.
class CommercialPolicy
  class InvalidConfiguration < StandardError; end
  class DestinationNotAllowed < StandardError; end
  class CheckoutDisabled < StandardError; end

  attr_reader :configuration

  def self.load
    new(YAML.safe_load_file(Rails.root.join("config/commercial_policy.yml"), aliases: false))
  end

  def initialize(configuration)
    # Own an immutable copy, including when a caller supplies a mutable hash.
    @configuration = configuration.deep_dup
    validate!
    deep_freeze(@configuration)
    freeze
  end

  def version
    configuration.fetch("version")
  end

  def checkout_enabled?
    configuration.fetch("commercial_checkout_enabled")
  end

  # The server classifies the delivery destination. Only the configured SKUs are covered.
  def fiscal_for(country_code:, department_code:)
    preview_shipping_cents(mode: "relay", products_after_discount_cents: 0,
      country_code: country_code, department_code: department_code)
    zone = zone_for(country_code: country_code, department_code: department_code)
    fiscal = configuration.fetch("fiscal")
    rate = fiscal.fetch("territorial_rates_basis_points").fetch(zone)
    reference = "#{fiscal.fetch('territorial_reference')}:#{zone}"
    rule = { "rate_bps" => rate, "reference" => reference, "validation_state" => "validated" }
    { "version" => "22E1-territorial-v1", "reference" => reference, "validation_state" => "validated",
      "products" => fiscal.fetch("products").to_h { |sku, _| [ sku, rule.dup ] },
      "shipping" => rule.merge("classification" => "accessory_to_goods_sale") }
  end

  def assert_checkout_enabled!
    raise CheckoutDisabled, "Politique préparatoire : activation distincte après les tickets 21K à 21O."
  end

  # New selections use the postal prefix. Historical selections keep their
  # department codes. Both Corsican departments share the same territorial rules.
  def zone_for(country_code:, department_code: nil)
    return unless country_code == configuration.dig("geography", "country_code")
    return "corsica" if department_code == "20"

    configuration.dig("geography", "zones").find do |_name, zone|
      zone.fetch("department_codes").include?(department_code)
    end&.first
  end

  def preview_shipping_cents(mode:, products_after_discount_cents:, country_code:, department_code: nil, loyalty_order: false)
    price = shipping_cents(mode: mode, products_after_discount_cents: products_after_discount_cents, loyalty_order: loyalty_order)
    name = zone_for(country_code: country_code, department_code: department_code)
    zone = configuration.dig("geography", "zones", name) if name
    unless zone && zone.fetch("enabled_for_preview") &&
        (name != "corsica" || zone.fetch("conditions_validation_state") == "validated")
      raise DestinationNotAllowed, "Destination exclue ou conditions de livraison non validées."
    end

    price
  end

  # Estimate before checking the destination and delivery availability.
  def shipping_cents(mode:, products_after_discount_cents:, loyalty_order:)
    CommercialMoney.cents!(products_after_discount_cents)
    rule = configuration.fetch("delivery").fetch(mode) { raise ArgumentError, "Mode de livraison inconnu." }
    threshold = rule.fetch("free_from_products_after_discount_cents")
    return 0 if loyalty_order || (threshold && products_after_discount_cents >= threshold)

    rule.fetch("customer_price_cents")
  end

  private

  def validate!
    # This adapter intentionally cannot publish a policy, even by changing a flag
    # or configuring a Stripe key. Activation belongs to the later integration.
    unless configuration.fetch("publication_state") == "draft" &&
        configuration.fetch("commercial_checkout_enabled") == false
      raise InvalidConfiguration, "21J accepte uniquement une politique draft avec checkout désactivé."
    end
    unless configuration.fetch("version").is_a?(String) && configuration.fetch("version").present? &&
        configuration.fetch("currency") == "EUR" && configuration.fetch("prices_include_vat") == true
      raise InvalidConfiguration, "Version, devise EUR et prix TTC obligatoires."
    end
    delivery = configuration.fetch("delivery")
    raise InvalidConfiguration, "Deux modes relay/home requis." unless delivery.keys.sort == %w[home relay]

    delivery.each_value do |rule|
      price = rule.fetch("customer_price_cents")
      threshold = rule.fetch("free_from_products_after_discount_cents")
      unless price.is_a?(Integer) && price >= 0 && (threshold.nil? || threshold.is_a?(Integer) && threshold > 0)
        raise InvalidConfiguration, "Tarifs et seuils en centimes entiers requis."
      end
    end
    unless delivery.dig("home", "free_from_products_after_discount_cents").nil?
      raise InvalidConfiguration, "Aucune gratuité à domicile dans la politique 21J."
    end
    zones = configuration.fetch("geography").fetch("zones")
    unless zones.keys.sort == %w[continental_france corsica] && configuration.dig("geography", "country_code") == "FR"
      raise InvalidConfiguration, "Zones françaises explicites requises."
    end
    departments = zones.values.flat_map { |zone| zone.fetch("department_codes") }
    unless departments.all? { |code| code.is_a?(String) } && departments.uniq.size == departments.size
      raise InvalidConfiguration, "Codes de départements distincts requis."
    end
    zones.each_value do |zone|
      unless [ true, false ].include?(zone.fetch("enabled_for_preview")) &&
          %w[pending_validation validated].include?(zone.fetch("conditions_validation_state"))
        raise InvalidConfiguration, "État géographique invalide."
      end
    end
  rescue KeyError, TypeError, NoMethodError => error
    raise InvalidConfiguration, "Configuration incomplète : #{error.message}"
  end

  def deep_freeze(value)
    case value
    when Hash
      value.each { |key, item| deep_freeze(key); deep_freeze(item) }
    when Array
      value.each { |item| deep_freeze(item) }
    end
    value.freeze
  end
end
