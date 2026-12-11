module Delivery
  # Pure preparation from trusted server product snapshots, independent of carriers.
  # Family capacity is limited to the owner-confirmed physical trials.
  class PackagingSelector
    PRODUCTS = {
      "SVL-PAIL-S100" => { kind: :soft, net: 100, minimum_shipping: 100 },
      "SVL-COMP-100" => { kind: :soft, net: 100, minimum_shipping: 100 },
      "SVL-SPIRATHLON-110" => { kind: :soft, net: 110, minimum_shipping: 110 },
      "SVL-PAIL-P250" => { kind: :pot, net: 250, minimum_shipping: 289 }
    }.freeze

    def self.load
      new(profiles: YAML.safe_load_file(Rails.root.join("config/packaging_profiles.yml"), aliases: false))
    end

    def initialize(profiles:)
      @profiles = CommercialQuote.deep_freeze(CommercialQuote.canonical(profiles.deep_dup))
    end

    # Server adapter: never accepts browser product or weight attributes.
    def for_order_items(items)
      lines = items.map do |item|
        product = item.product
        sku = item.product_sku.presence || product&.sku
        same_reference = product && sku == product.sku
        { "sku" => sku, "quantity" => item.quantity,
          "net_weight_grams" => same_reference ? product.net_weight_grams : nil,
          "shipping_weight_grams" => same_reference ? product.shipping_weight_grams : nil }
      end
      call(lines: lines)
    end

    # lines: string-keyed hashes with sku, quantity, net_weight_grams and
    # shipping_weight_grams, read from reliable Product data by the server.
    # shipping_weight_grams includes the retail container, excluding this mailer.
    def call(lines:)
      return result(:empty_cart) if lines == []
      return result(:invalid_lines) unless valid_lines?(lines)
      return result(:unknown_product) unless lines.all? { |line| PRODUCTS.key?(line["sku"]) }

      packaging_id = theoretical_packaging(lines)
      profile = @profiles.is_a?(Hash) && @profiles[packaging_id]
      unless valid_weights?(lines)
        return result(:invalid_product_weight, packaging_id: packaging_id, profile: profile.is_a?(Hash) ? profile : nil)
      end

      contents_weight = lines.sum { |line| line.fetch("shipping_weight_grams") * line.fetch("quantity") }
      return result(:missing_profile, packaging_id: packaging_id, contents_weight: contents_weight) unless profile.is_a?(Hash)

      details = { packaging_id: packaging_id, contents_weight: contents_weight, profile: profile }
      return result(:provisional_profile, **details) unless profile["validation_state"] == "validated"
      return result(:unmeasured_profile, **details) unless measured?(profile)

      checks = profile.fetch("capacity_checks", [])
      return result(:capacity_unvalidated, **details) unless checks.is_a?(Array)

      contents = lines.to_h { |line| [ line.fetch("sku"), line.fetch("quantity") ] }
      unit_weights = lines.to_h { |line| [ line.fetch("sku"), line.fetch("shipping_weight_grams") ] }
      matches = checks.select do |check|
        check.is_a?(Hash) && check["contents"] == contents && check["unit_shipping_weights_grams"] == unit_weights
      end
      if matches.empty? && family_fits?(profile["family_capacity"], lines)
        return result(:physically_ready, **details, capacity_reference: profile.fetch("family_capacity").fetch("validation_reference"),
          observed_weight: observed_weight(profile, lines))
      end
      unless matches.one? && matches.sole["validation_state"] == "validated" && reference?(matches.sole["validation_reference"])
        return result(:capacity_unvalidated, **details)
      end

      check = matches.sole
      return result(:capacity_exceeded, **details) if check["fits"] == false
      return result(:capacity_unvalidated, **details) unless check["fits"] == true

      result(:physically_ready, **details, capacity_reference: check.fetch("validation_reference"),
        observed_weight: observed_weight(profile, lines))
    end

    private

    def valid_lines?(lines)
      lines.is_a?(Array) && lines.any? && lines.all? do |line|
        line.is_a?(Hash) && line["sku"].is_a?(String) && line["sku"].present? &&
          line["quantity"].is_a?(Integer) && line["quantity"].between?(1, 2_147_483_647)
      end && lines.map { |line| line["sku"] }.uniq.size == lines.size
    end

    def valid_weights?(lines)
      lines.all? do |line|
        product = PRODUCTS.fetch(line.fetch("sku"))
        weight = line["shipping_weight_grams"]
        line["net_weight_grams"] == product.fetch(:net) && line["net_weight_grams"].is_a?(Integer) &&
          weight.is_a?(Integer) && weight >= product.fetch(:minimum_shipping)
      end
    end

    def theoretical_packaging(lines)
      pots = lines.sum { |line| PRODUCTS.fetch(line.fetch("sku")).fetch(:kind) == :pot ? line.fetch("quantity") : 0 }
      soft = lines.sum { |line| PRODUCTS.fetch(line.fetch("sku")).fetch(:kind) == :soft ? line.fetch("quantity") : 0 }
      return "CARTON_M" if (pots.positive? && soft.positive?) || pots >= 3 || soft >= 7
      return "G/7" if soft >= 4

      "E/5"
    end

    def family_fits?(capacity, lines)
      capacity.is_a?(Hash) && reference?(capacity["validation_reference"]) &&
        capacity["maximum_units"].is_a?(Integer) && capacity["maximum_units"].positive? &&
        lines.sum { |line| line.fetch("quantity") } <= capacity["maximum_units"] &&
        lines.all? do |line|
          PRODUCTS.fetch(line.fetch("sku")).fetch(:kind).to_s == capacity["kind"] &&
            capacity.fetch("unit_shipping_weights_grams", {})[line.fetch("sku")] == line.fetch("shipping_weight_grams")
        end
    end

    def observed_weight(profile, lines)
      trial = profile["reference_trial"]
      return unless trial.is_a?(Hash) && trial["observed_weight_grams"].is_a?(Integer) && trial["observed_weight_grams"].positive?

      contents = lines.to_h { |line| [ line.fetch("sku"), line.fetch("quantity") ] }
      weights = lines.to_h { |line| [ line.fetch("sku"), line.fetch("shipping_weight_grams") ] }
      trial["observed_weight_grams"] if trial["contents"] == contents && trial["unit_shipping_weights_grams"] == weights
    end

    def measured?(profile)
      dimensions = profile["exterior_dimensions_mm"]
      reference?(profile["validation_reference"]) &&
        dimensions.is_a?(Array) && dimensions.size == 3 && dimensions.all? { |value| value.is_a?(Integer) && value.positive? } &&
        profile["packaging_weight_grams"].is_a?(Integer) && profile["packaging_weight_grams"].positive?
    end

    def reference?(value)
      value.is_a?(String) && value.strip.present?
    end

    def result(code, packaging_id: nil, contents_weight: nil, profile: nil, capacity_reference: nil, observed_weight: nil)
      packaging_weight = profile && profile["packaging_weight_grams"]
      packaging_weight = nil unless packaging_weight.is_a?(Integer) && packaging_weight.positive?
      CommercialQuote.deep_freeze({
        "code" => code.to_s, "packaging_id" => packaging_id,
        "contents_weight_grams" => contents_weight, "packaging_weight_grams" => packaging_weight,
        "parcel_weight_grams" => contents_weight && packaging_weight && contents_weight + packaging_weight,
        "observed_reference_weight_grams" => observed_weight,
        "profile" => profile, "capacity_reference" => capacity_reference,
        "physical_capacity_validated" => code == :physically_ready,
        "manual_preparation_required" => code != :physically_ready,
        "carrier_eligibility" => "unchecked", "relay_availability" => "unchecked",
        "shipping_authorized" => false, "commercial_checkout_enabled" => false
      })
    end
  end
end
