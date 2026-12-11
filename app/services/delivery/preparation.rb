require "timeout"

module Delivery
  # Shared signed selection for preview and closed checkout. Never creates shipments.
  class Preparation
    class Error < StandardError
      attr_reader :code, :reason

      def initialize(message, code: :unavailable, reason: nil)
        @code = code
        @reason = reason
        super(message)
      end
    end

    class UnconfiguredProvider
      def resolve(**)
        unavailable!
      end

      def search(**)
        unavailable!
      end

      def verify(**)
        unavailable!
      end

      private

      def unavailable!
        raise Error.new("La vérification des adresses et des services de livraison n’est pas encore configurée. Aucun choix n’a été enregistré.", code: :not_configured)
      end
    end

    PURPOSE = "delivery-preview-selection-v1"
    TOKEN_LIFETIME = 10.minutes
    ADDRESS_FIELDS = %w[country_code department_code street postcode city reference source].freeze
    CHOICE_FIELDS = %w[country_code department_code reference name street postcode city kind service_code contract_reference source destination_reference].freeze

    attr_reader :policy

    def self.build(configuration: nil)
      # A developer's .env must never enable live HTTP in the automatic suite.
      # HTTP tests explicitly inject a configuration and transport doubles.
      configuration ||= Rails.env.test? ? SendcloudConfiguration.new : SendcloudConfiguration.load
      if configuration.configured?
        provider = SendcloudRelay.new(configuration: configuration)
        new(address_resolver: provider, relay_provider: provider, home_provider: SendcloudRelay::Home.new(provider))
      else
        provider = UnconfiguredProvider.new
        new(address_resolver: provider, relay_provider: provider, home_provider: provider)
      end
    end

    def initialize(address_resolver:, relay_provider:, home_provider:, simulation: false,
      verifier: Rails.application.message_verifier(PURPOSE), clock: -> { Time.current })
      raise ArgumentError, "Les données simulées sont réservées aux tests." if simulation && !Rails.env.test?

      @address_resolver, @relay_provider, @home_provider = address_resolver, relay_provider, home_provider
      @simulation, @verifier, @clock = simulation, verifier, clock
      @policy = CommercialPolicy.load
    end

    def search(request, owner:)
      validate_owner!(owner)
      address, origin = resolved_address(request, map: request.mode == "relay")
      choices = if request.mode == "relay"
        @relay_provider.search(address: address)
      else
        [ @home_provider.verify(address: address) ]
      end
      unless choices.is_a?(Array) && choices.size <= 20
        raise Error, "La réponse du service de livraison est invalide. Veuillez réessayer."
      end
      choices = choices.map do |raw|
        choice = validated_choice(raw, request, address)
        result = choice.merge("selection_token" => sign_choice(request, address, choice, owner))
        position = MapPosition.read(raw["position"]) if origin
        result["position"] = position if position
        result
      end
      if choices.map { |choice| [ choice["country_code"], choice["reference"] ] }.uniq.size != choices.size
        raise Error, "La liste des services de livraison est incohérente. Relancez la recherche."
      end
      CommercialQuote.deep_freeze({ "address" => address, "choices" => choices, "map_origin" => origin, "test_data" => @simulation })
    rescue Timeout::Error, IOError, SocketError
      raise Error, "Le service de livraison ne répond pas. Veuillez réessayer sans conserver une ancienne sélection."
    end

    def select_pickup(request, reference:, owner:)
      validate_owner!(owner)
      unless request.mode == "relay" && reference.is_a?(String) && reference.match?(/\A[0-9]{1,20}\z/)
        raise Error.new("Choisissez un Point Relais ou Locker dans le sélecteur.", code: :service_unavailable)
      end

      address, = resolved_address(request)
      choice = verify_choice(request, address, reference)
      [ selection_snapshot(request, address, choice), sign_choice(request, address, choice, owner) ]
    rescue Timeout::Error, IOError, SocketError
      raise Error, "La disponibilité ne peut pas être confirmée. Relancez la recherche avant de choisir votre livraison."
    end

    def select(request, token:, owner:)
      validate_owner!(owner)
      payload = token.is_a?(String) && token.bytesize <= 8192 && @verifier.verified(token, purpose: PURPOSE)
      unless payload.is_a?(Hash) && payload["owner"] == owner && payload["request"] == request.fingerprint &&
          payload["mode"] == request.mode && payload["policy_version"] == policy.version
        raise Error.new("Ce choix a expiré ou ne correspond plus à votre adresse. Relancez la recherche.", code: :stale_selection)
      end
      address, = resolved_address(request)
      unless payload["address"] == digest(address)
        raise Error.new("L’adresse vérifiée a changé. Relancez la recherche et confirmez le nouveau choix.", code: :stale_selection)
      end
      choice = verify_choice(request, address, payload.fetch("reference"))
      unless payload["choice"] == digest(choice)
        raise Error.new("Le service ou le point relais a changé. Relancez la recherche.", code: :stale_selection)
      end
      selection_snapshot(request, address, choice)
    rescue Timeout::Error, IOError, SocketError
      raise Error, "La disponibilité ne peut pas être confirmée. Relancez la recherche avant de choisir votre livraison."
    end

    private

    def sign_choice(request, address, choice, owner)
      @verifier.generate({ "owner" => owner, "request" => request.fingerprint,
        "address" => digest(address), "choice" => digest(choice), "reference" => choice.fetch("reference"),
        "mode" => request.mode, "policy_version" => policy.version }, expires_in: TOKEN_LIFETIME, purpose: PURPOSE)
    end

    def verify_choice(request, address, reference)
      provider = request.mode == "relay" ? @relay_provider : @home_provider
      raw = provider.verify(address: address, country_code: address.fetch("country_code"), reference: reference)
      choice = validated_choice(raw, request, address)
      unless reference == choice.fetch("reference")
        raise Error.new("Le point proposé a changé. Choisissez à nouveau votre livraison.", code: :stale_selection)
      end
      choice
    end

    def selection_snapshot(request, address, choice)
      CommercialQuote.deep_freeze({ "snapshot_version" => "21L-selection-v1", "policy_version" => policy.version,
        "customer_zone" => "metropolitan_france", "technical_zone" => policy.zone_for(country_code: choice.fetch("country_code"), department_code: choice.fetch("department_code")),
        "mode" => request.mode, "recipient" => request.attributes.slice("first_name", "last_name", "phone"),
        "search_address" => address, "service" => choice, "checked_at" => @clock.call.utc.iso8601(6),
        "test_data" => @simulation, "commercial_checkout_enabled" => false })
    end

    def validate_owner!(owner)
      unless owner.is_a?(String) && owner.match?(/\A[a-f0-9]{64}\z/)
        raise Error.new("Votre session de livraison a changé. Relancez la recherche.", code: :stale_selection)
      end
    end

    def digest(value)
      Digest::SHA256.hexdigest(JSON.generate(CommercialQuote.canonical(value)))
    end

    def proof!(value, fields)
      unless value.is_a?(Hash) && value["verified"] == true && value["simulated"] == @simulation &&
          fields.all? { |field| value[field].is_a?(String) && value[field].strip.present? && value[field].length <= 250 }
        raise Error, "Le service n’a pas fourni de vérification exploitable. Aucun choix n’a été enregistré."
      end
      value.slice(*fields).transform_values(&:dup)
    end

    def resolved_address(request, map: false)
      unless request.valid?
        raise Error.new("Vérifiez les coordonnées de livraison.", code: :invalid_address, reason: :delivery_fields)
      end

      raw = @address_resolver.resolve(address: request.address_attributes)
      address = proof!(raw, ADDRESS_FIELDS)
      validate_geography!(address)
      [ address, map ? MapPosition.read(raw["position"]) : nil ]
    end

    def validate_geography!(address)
      # Only provider-resolved department codes enter policy classification.
      # Both the searched address and the actual relay destination are checked.
      policy.preview_shipping_cents(mode: "relay", products_after_discount_cents: 0,
        country_code: address.fetch("country_code"), department_code: address.fetch("department_code"))
    rescue CommercialPolicy::DestinationNotAllowed
      raise Error.new("Cette destination n’est pas encore desservie par notre boutique.", code: :destination_not_allowed)
    end

    def validated_choice(raw, request, address)
      choice = proof!(raw, CHOICE_FIELDS)
      unless raw["available"] == true && choice["country_code"] == address["country_code"] &&
          raw["contract_validated"] == true && [ true, false ].include?(raw["phone_required"]) &&
          choice["destination_reference"] == address["reference"] &&
          (request.mode == "relay" ? %w[relay locker].include?(choice["kind"]) : choice["kind"] == "home")
        raise Error.new("Ce service ou ce point relais n’est pas disponible pour cette adresse. Choisissez une autre livraison.", code: :service_unavailable)
      end
      if raw["phone_required"] && request.phone.blank?
        raise Error.new("Ce service exige un numéro de téléphone. Complétez vos coordonnées.", code: :invalid_recipient)
      end
      if request.mode == "home" && %w[country_code department_code street postcode city].any? { |field| choice[field] != address[field] }
        raise Error.new("Le service ne correspond pas à l’adresse de domicile vérifiée.", code: :service_unavailable)
      end
      choice["phone_required"] = raw["phone_required"]
      # Preserve server-read broker identity/state in the signed choice. A changed
      # broker (or a transition to/from a null contract) requires a new selection.
      choice["sendcloud_contract"] = raw["sendcloud_contract"].deep_dup if raw["sendcloud_contract"].is_a?(Hash)
      validate_geography!(choice)
      choice
    end
  end
end
