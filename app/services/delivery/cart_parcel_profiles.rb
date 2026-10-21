module Delivery
  # Trusted server registry, deliberately empty by default. Exact basket matches;
  # no net-weight estimate or diagnostic profile can become an operational parcel.
  class CartParcelProfiles
    class Profile
      attr_reader :configuration, :snapshot

      def initialize(contents:, configuration:, reference:, validation_state:, diagnostics_only: false)
        unless validation_state == "validated" && diagnostics_only == false && reference.is_a?(String) && reference.present? &&
            configuration.instance_of?(SendcloudConfiguration) && configuration.parcel_configured? &&
            contents.is_a?(Hash) && contents.any? && contents.all? { |sku, qty| sku.is_a?(String) && sku.present? && qty.is_a?(Integer) && qty.positive? }
          raise Preparation::Error.new("Aucun profil colis validé pour ce panier.", code: :unvalidated_parcel)
        end
        @configuration = configuration
        @snapshot = CommercialQuote.deep_freeze(CommercialQuote.canonical(
          "contents" => contents, "reference" => reference, "validation_state" => validation_state,
          "configuration_reference" => configuration.profile_reference,
          "parcel" => configuration.parcel, "sender" => configuration.sender_address))
        freeze
      end
    end

    def initialize(profiles: [])
      @profiles = profiles.dup.freeze
    end

    # Preparation only: does not populate the operational registry or certify a
    # carrier service. Callers supply product weights reread on the server.
    def packaging_for_lines(lines, selector: PackagingSelector.load)
      selector.call(lines: lines)
    end

    def for_lines!(lines)
      contents = lines.to_h { |line| [ line.fetch("sku"), line.fetch("quantity") ] }
      matches = @profiles.select { |profile| profile.instance_of?(Profile) && profile.snapshot.fetch("contents") == contents }
      unless matches.one? && matches.sole.configuration.profile_reference == matches.sole.snapshot.fetch("configuration_reference")
        raise Preparation::Error.new("Aucun profil colis validé pour ce panier.", code: :unvalidated_parcel)
      end
      matches.sole
    end
  end
end
