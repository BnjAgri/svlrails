module Delivery
  # Local draft only. No provider client, shipment, configuration or authorization.
  class SendcloudParcelPreparation
    # Operational caution, not a carrier tariff: round estimates UP to 50 g.
    ESTIMATE_STEP_GRAMS = 50

    # weight_grams is reserved for the future authenticated admin label action.
    # Omission uses the proposed weight; no individual weighing proof is required.
    def call(selection:, weight_grams: nil, weight_bands: [], bands_reference: nil)
      estimate = selection.fetch("parcel_weight_grams")
      observed = selection.fetch("observed_reference_weight_grams")
      suggested_weight = if estimate
        observed ? [ observed, estimate ].max : estimate.ceildiv(ESTIMATE_STEP_GRAMS) * ESTIMATE_STEP_GRAMS
      end
      weight = weight_grams.nil? ? suggested_weight : corrected_weight!(weight_grams, estimate)
      known_bands = bands_reference.is_a?(String) && bands_reference.strip.present? && valid_bands?(weight_bands)
      bands = known_bands ? weight_bands : []
      matches = weight ? bands.select { |band| band.fetch("min_grams") <= weight && weight < band.fetch("max_grams") } : []
      near_limit = weight && bands.any? do |band|
        [ band.fetch("min_grams"), band.fetch("max_grams") ].any? { |limit| (weight - limit).abs <= ESTIMATE_STEP_GRAMS }
      end
      dimensions = selection.dig("profile", "exterior_dimensions_mm")
      parcel = if selection.fetch("physical_capacity_validated") && weight && dimensions
        length, width, height = dimensions.map { |mm| mm.ceildiv(10).to_s }
        { "weight" => { "value" => weight.to_s, "unit" => "g" },
          "dimensions" => { "length" => length, "width" => width, "height" => height, "unit" => "cm" } }
      end
      basis = if !weight_grams.nil?
        "manual_correction"
      elsif suggested_weight
        observed ? "observed_reference_or_higher_estimate" : "rounded_estimate"
      end
      CommercialQuote.deep_freeze({ "parcel" => parcel, "suggested_weight_grams" => suggested_weight, "weight_grams" => weight,
        "weight_basis" => basis, "near_weight_boundary" => !!near_limit,
        "weight_band" => matches.one? ? matches.sole.deep_dup : nil,
        "bands_reference" => known_bands ? bands_reference.dup : nil,
        "shipping_authorized" => false, "commercial_checkout_enabled" => false })
    end

    private

    def corrected_weight!(value, estimate)
      # Same seven-digit integer format as SendcloudConfiguration. This is a
      # technical bound, not a carrier maximum or a negotiated tariff threshold.
      weight = value.to_i if value.is_a?(String) && value.match?(/\A[1-9]\d{0,6}\z/)
      weight = value if value.is_a?(Integer)
      unless weight && weight.between?(1, 9_999_999) && estimate.is_a?(Integer) && estimate.positive? && weight >= estimate
        raise Preparation::Error.new("Le poids doit être un entier positif en grammes, cohérent avec les produits et la tare.", code: :invalid_parcel_weight)
      end
      weight
    end

    def valid_bands?(bands)
      bands.is_a?(Array) && bands.any? && bands.all? do |band|
        band.is_a?(Hash) && band["min_grams"].is_a?(Integer) && band["max_grams"].is_a?(Integer) &&
          band["min_grams"] >= 0 && band["max_grams"] > band["min_grams"]
      end
    end
  end
end
