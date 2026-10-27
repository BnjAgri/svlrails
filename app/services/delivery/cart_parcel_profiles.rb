module Delivery
  # Reuses the measured packaging and weight preparation for ordinary baskets.
  # Explicit profiles remain available to the existing isolated test/sandbox flows.
  class CartParcelProfiles
    class Profile
      attr_reader :configuration, :snapshot

      def initialize(contents:, configuration:, reference:, validation_state:, diagnostics_only: false, preparation: nil)
        unless validation_state == "validated" && diagnostics_only == false && reference.is_a?(String) && reference.present? &&
            configuration.instance_of?(SendcloudConfiguration) && configuration.parcel_configured? &&
            contents.is_a?(Hash) && contents.any? && contents.all? { |sku, qty| sku.is_a?(String) && sku.present? && qty.is_a?(Integer) && qty.positive? }
          raise Preparation::Error.new("Aucun profil colis validé pour ce panier.", code: :unvalidated_parcel)
        end
        @configuration = configuration
        @snapshot = CommercialQuote.deep_freeze(CommercialQuote.canonical(
          "contents" => contents, "reference" => reference, "validation_state" => validation_state,
          "configuration_reference" => configuration.profile_reference,
          "parcel" => configuration.parcel, "sender" => configuration.sender_address,
          "preparation" => preparation))
        freeze
      end
    end

    def initialize(profiles: [], configuration: nil)
      @profiles = profiles.dup.freeze
      @configuration = configuration
    end

    # Preparation only: does not populate the operational registry or certify a
    # carrier service. Callers supply product weights reread on the server.
    def packaging_for_lines(lines, selector: PackagingSelector.load)
      selector.call(lines: lines)
    end

    def for_lines!(lines)
      return prepared_profile!(lines) if @profiles.empty?

      contents = lines.to_h { |line| [ line.fetch("sku"), line.fetch("quantity") ] }
      matches = @profiles.select { |profile| profile.instance_of?(Profile) && profile.snapshot.fetch("contents") == contents }
      unless matches.one? && matches.sole.configuration.profile_reference == matches.sole.snapshot.fetch("configuration_reference")
        raise Preparation::Error.new("Aucun profil colis validé pour ce panier.", code: :unvalidated_parcel)
      end
      matches.sole
    end

    private

    def prepared_profile!(lines)
      weights = YAML.safe_load_file(Rails.root.join("config/product_shipping_weights.yml"), aliases: false)
      lines = lines.map do |line|
        reference = weights[line["sku"]]
        if line["shipping_weight_grams"].nil? && reference && line["net_weight_grams"] == reference["net_weight_grams"]
          line.merge("shipping_weight_grams" => reference.fetch("shipping_weight_grams"))
        else
          line
        end
      end
      packaging = packaging_for_lines(lines)
      preparation = SendcloudParcelPreparation.new.call(selection: packaging)
      # Physical fit may still need the owner's normal packing check. This is
      # a parcel proposal, never a claim of a measured weight or carrier approval.
      dimensions = packaging.dig("profile", "exterior_dimensions_mm")
      weight = preparation["weight_grams"]
      unless weight && dimensions.is_a?(Array) && dimensions.size == 3 &&
          packaging.dig("profile", "validation_state") == "validated"
        raise Preparation::Error.new("Les poids produits ou les dimensions du colis ne sont pas disponibles.", code: :unvalidated_parcel)
      end
      parcel = { "weight" => { "value" => weight.to_s, "unit" => "g" },
        "dimensions" => %w[length width height].zip(dimensions.map { |mm| mm.ceildiv(10).to_s }).to_h.merge("unit" => "cm") }
      configuration = @configuration || (Rails.env.test? ? SendcloudConfiguration.new : SendcloudConfiguration.load)
      configuration = configuration.with_parcel(parcel: parcel,
        reference: packaging.fetch("profile").fetch("validation_reference"))
      contents = lines.to_h { |line| [ line.fetch("sku"), line.fetch("quantity") ] }
      Profile.new(contents: contents, configuration: configuration,
        reference: "22E1:#{packaging.fetch('packaging_id')}:#{preparation.fetch('weight_basis')}", validation_state: "validated",
        preparation: packaging.slice("packaging_id", "physical_capacity_validated", "manual_preparation_required")
          .merge("weight_basis" => preparation.fetch("weight_basis")))
    end
  end
end
