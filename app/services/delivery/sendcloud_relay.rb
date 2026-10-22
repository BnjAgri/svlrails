require "bigdecimal"
require "time"

module Delivery
  class SendcloudRelay
    CARRIER = "mondial_relay"
    MAX_CHOICES = 5
    CONTRACT_PAGE_SIZE = 100
    MAX_CONTRACT_PAGES = 3

    class UnverifiedHome
      def verify(**)
        raise Preparation::Error.new("La couverture de votre adresse par Mondial Relay Home n’est pas encore vérifiable dans cet aperçu.", code: :home_unverified)
      end
    end

    def initialize(configuration: SendcloudConfiguration.load, resolver: IgnAddressResolver.new, points: nil, shipping: nil)
      @configuration, @resolver = configuration, resolver
      @points = points || HttpJson.new(service: :points, authorization: configuration.authorization)
      @shipping = shipping || HttpJson.new(service: :shipping, authorization: configuration.authorization)
    end

    def inspect
      "#<Delivery::SendcloudRelay credentials=[FILTERED]>"
    end

    def resolve(address:)
      validate_configuration!
      @resolver.resolve(address: address)
    end

    def search(address:)
      validate_configuration!
      listing = @points.get("service-points", country_code: "FR", use_integration_carriers: true,
        address: "#{address.fetch('street')}, #{address.fetch('postcode')} #{address.fetch('city')}", radius: 10000, limit: MAX_CHOICES)
      data = data!(listing)
      geocoding = data.fetch("geocoding")
      unless geocoding.is_a?(Hash) && geocoding["status"] == "matched" && %w[house_number street].include?(geocoding["precision"])
        raise Preparation::Error.new("Sendcloud n’a pas localisé votre adresse avec assez de précision. Vérifiez votre saisie.", code: :invalid_address)
      end
      points = data.fetch("results")
      invalid! unless points.is_a?(Array) && points.size <= MAX_CHOICES && points.all? { |point| point.is_a?(Hash) }
      references = points.map { |point| reference!(point.fetch("id")) }
      invalid! unless references.uniq.size == references.size
      contracts = {} # Shared only for this search, never between confirmations.
      points.filter_map do |point|
        begin
          normalize(point, address, contracts: contracts)
        rescue Preparation::Error => error
          raise unless %i[service_unavailable not_found destination_not_allowed].include?(error.code)
          nil
        end
      end
    rescue KeyError, TypeError
      invalid!
    end

    def verify(address:, country_code:, reference:, printable: false)
      validate_configuration!
      unavailable! unless country_code == "FR" && address["country_code"] == "FR"
      reference = reference!(reference)
      point = data!(@points.get("service-points/#{reference}"))
      invalid! unless reference!(point.fetch("id")) == reference
      carrier_reference = text!(point.fetch("carrier_service_point_id"))
      scope = data!(@points.get("service-points", country_code: "FR", use_integration_carriers: true,
        carrier_service_point_id: [ carrier_reference ], limit: MAX_CHOICES)).fetch("results")
      invalid! unless scope.is_a?(Array) && scope.size <= MAX_CHOICES && scope.all? { |entry| entry.is_a?(Hash) }
      unavailable! unless scope.any? { |entry| reference!(entry.fetch("id")) == reference && entry.dig("carrier", "code") == CARRIER }
      normalize(point, address, printable: printable)
    rescue KeyError, TypeError
      invalid!
    end

    # Explicit opt-in discovery check. No parcel, priced quote, label or address change.
    def diagnostics
      listing = data!(@points.get("service-points", country_code: "FR", use_integration_carriers: true, address: "Paris, France", limit: 1))
      results = listing.fetch("results")
      invalid! unless results.is_a?(Array) && results.size <= 1 && results.all? { |point| point.is_a?(Hash) }
      response = @shipping.post("shipping-options", { "carrier_code" => CARRIER, "calculate_quotes" => false })
      invalid! unless response.is_a?(Hash) && response.key?("data") &&
        (response["data"].nil? || (response["data"].is_a?(Array) && response["data"].size <= 100 && response["data"].all? { |option| option.is_a?(Hash) }))
      options = response["data"]&.filter_map do |option|
        next unless option.dig("carrier", "code") == CARRIER
        { "code" => text!(option.fetch("code")) }.merge(contract_details(option))
      end
      { "connection" => "accepted", "parcel_configured" => @configuration.parcel_configured?,
        "returned_carriers" => results.map { |point| point.fetch("carrier").fetch("code") }.uniq,
        "result_count" => results.size, "shipping_options" => options,
        "options_need_context" => response["data"].nil?, "eligibility_verified" => false }
    rescue KeyError, TypeError
      invalid!
    end

    private

    # A null contract appears in Sendcloud's official shipping-option examples.
    # Missing and malformed contracts remain distinct; neither implies eligibility.
    def contract_details(option)
      contract = option["contract"]
      status = if !option.key?("contract")
        "missing"
      elsif contract.nil?
        "null"
      elsif contract.is_a?(Hash) && contract["id"].is_a?(Integer) && contract["id"].positive? &&
          (!contract.key?("carrier_code") || contract["carrier_code"] == CARRIER)
        "present"
      else
        "invalid"
      end
      { "contract_status" => status, "contract_id" => status == "present" ? contract["id"].to_s : nil }
    end

    def matching_contract?(option, contracts:)
      contract = contract_details(option)
      if @configuration.contract_mode == "direct"
        contract["contract_status"] == "present" && contract["contract_id"] == @configuration.contract_id
      else
        return false unless option["functionalities"].is_a?(Hash) && option["functionalities"]["direct_contract_only"] == false
        return true if contract["contract_status"] == "null"
        return false unless contract["contract_status"] == "present"

        # Shipping Options v3 only describes an ID/carrier, not the contract type.
        # The individual broker endpoint can return 404. Use the authenticated
        # complete list, matching the exact option ID without any fallback.
        id = contract.fetch("contract_id")
        raise contracts[:error] if contracts[:error]
        listing = contracts[:listing] ||= contract_list!
        matches = listing.select { |entry| entry["id"] == option.dig("contract", "id") }
        return false unless matches.one?
        details = contracts[id] = matches.sole
        details["type"] == "broker" &&
          details.dig("carrier", "code") == CARRIER && details["country_code"] == "FR" &&
          %w[active validating].include?(details["state"])
      end
    rescue Preparation::Error => error
      contracts[:error] = error # A failed list is not retried for each relay.
      raise
    end

    def contract_list!
      entries, cursors = [], []
      cursor = nil
      MAX_CONTRACT_PAGES.times do
        link = nil
        params = { page_size: CONTRACT_PAGE_SIZE }
        params[:cursor] = cursor if cursor
        response = @shipping.get("contracts", params) { |header| link = header }
        invalid! unless response.is_a?(Hash) && response["data"].is_a?(Array) && response["data"].size <= CONTRACT_PAGE_SIZE &&
          response["data"].all? { |entry| entry.is_a?(Hash) && entry["id"].is_a?(Integer) && entry["id"].positive? }
        entries.concat(response["data"])
        invalid! unless entries.pluck("id").uniq.size == entries.size
        cursor = next_contract_cursor!(link)
        return entries unless cursor
        invalid! if response["data"].empty? || cursors.include?(cursor)
        cursors << cursor
      end
      invalid! # No proof from a truncated list, even if the ID was already found.
    end

    def next_contract_cursor!(link)
      return nil if link.nil?
      invalid! unless link.is_a?(String) && link.bytesize <= 4096 && !link.match?(/[[:cntrl:]]/)
      links = link.split(",", -1).map do |part|
        match = /\A\s*<([^<>]+)>\s*;\s*rel="(next|prev)"\s*\z/.match(part)
        invalid! unless match
        uri = URI.parse(match[1])
        invalid! unless uri.scheme == "https" && uri.host == "panel.sendcloud.sc" && uri.port == 443 &&
          uri.userinfo.nil? && uri.fragment.nil? && %w[/api/v3/contracts /api/v3/contracts/].include?(uri.path)
        pairs = URI.decode_www_form(uri.query.to_s)
        query = pairs.to_h
        cursor = query["cursor"]
        invalid! unless query.size == pairs.size && (query.keys - %w[cursor page_size]).empty? &&
          (!query.key?("page_size") || query["page_size"] == CONTRACT_PAGE_SIZE.to_s) &&
          cursor.present? && cursor.bytesize <= 1024 && !cursor.match?(/[[:cntrl:]]/)
        [ match[2], cursor ]
      end
      invalid! unless links.any? && links.size <= 2 && links.map(&:first).uniq.size == links.size
      links.to_h["next"] # Rebuild the fixed endpoint; never follow an arbitrary URL.
    rescue URI::InvalidURIError, ArgumentError
      invalid!
    end

    def validate_configuration!
      @configuration.authorization
      unless @configuration.parcel_configured?
        raise Preparation::Error.new("Le service, l’adresse expéditeur et le colis emballé doivent être configurés et validés avant la sélection Sendcloud.", code: :parcel_not_configured)
      end
    end

    def normalize(point, address, contracts: {}, printable: false)
      id = reference!(point.fetch("id"))
      carrier = point.fetch("carrier")
      destination = point.fetch("address")
      invalid! unless carrier.is_a?(Hash) && destination.is_a?(Hash)
      unavailable! unless carrier["code"] == CARRIER && destination["country_code"] == "FR" && point["is_expired"] == false
      invalid! unless [ true, false ].include?(point["is_open_tomorrow"]) && (point["next_open_at"].nil? || point["next_open_at"].is_a?(String))
      next_open = point["next_open_at"] && Time.iso8601(point["next_open_at"])
      unavailable! unless point["is_open_tomorrow"] == true || (next_open && next_open.between?(Time.current, 7.days.from_now))
      kind = { "servicepoint" => "relay", "locker" => "locker" }[point["general_shop_type"]]
      unavailable! unless kind
      text!(point.fetch("name"))
      %w[street postal_code city].each { |key| text!(destination.fetch(key)) }
      house = destination.fetch("house_number")
      invalid! unless house.is_a?(String) && house.length <= 50
      canonical = @resolver.resolve(address: { "country_code" => "FR", "street" => [ house, destination["street"] ].reject(&:blank?).join(" "),
        "postcode" => destination["postal_code"], "city" => destination["city"] })
      unavailable! unless canonical["verified"] == true && canonical["simulated"] == false && canonical["country_code"] == "FR"
      policy = CommercialPolicy.new(YAML.safe_load_file(Rails.root.join("config/commercial_policy_21l_draft.yml"), aliases: false))
      policy.preview_shipping_cents(mode: "relay", products_after_discount_cents: 0,
        country_code: canonical.fetch("country_code"), department_code: canonical.fetch("department_code"))
      available = data!(@points.post("service-points/#{id}/check-availability"))["is_available"]
      invalid! unless [ true, false ].include?(available)
      unavailable! unless available
      contract = validate_option!(id, canonical, contracts: contracts, printable: printable, kind: kind)
      { "country_code" => "FR", "department_code" => canonical.fetch("department_code"), "reference" => id,
        "name" => point["name"], "street" => canonical.fetch("street"), "postcode" => canonical.fetch("postcode"), "city" => canonical.fetch("city"),
        "kind" => kind, "service_code" => @configuration.shipping_option_code,
        "contract_reference" => @configuration.profile_reference,
        "source" => "sendcloud-service-points-v3", "destination_reference" => address.fetch("reference"),
        "verified" => true, "simulated" => false, "available" => true, "contract_validated" => true, "phone_required" => true }.tap do |choice|
          # Qualification for this preview is not permission to purchase a label.
          choice["sendcloud_contract"] = contract if contract
        end
    rescue KeyError, TypeError, ArgumentError
      invalid!
    rescue CommercialPolicy::DestinationNotAllowed
      raise Preparation::Error.new("Cette destination n’est pas encore desservie par notre boutique.", code: :destination_not_allowed)
    end

    def validate_option!(point_id, address, contracts:, printable: false, kind: nil)
      response = @shipping.post("shipping-options", {
        "from_address" => @configuration.sender_address,
        "to_address" => { "country_code" => "FR", "postal_code" => address.fetch("postcode"), "city" => address.fetch("city"), "address_line_1" => address.fetch("street") },
        "to_service_point" => { "id" => point_id }, "parcels" => [ @configuration.parcel ],
        "carrier_code" => CARRIER,
        "shipping_option_code" => @configuration.shipping_option_code, "calculate_quotes" => false
      }.tap { |body| body["contract_id"] = @configuration.contract_id.to_i if @configuration.contract_mode == "direct" })
      invalid! unless response.is_a?(Hash) && response["data"].is_a?(Array) && response["data"].size <= 100 && response["data"].all? { |option| option.is_a?(Hash) }
      matching = response["data"].select { |option| option["code"] == @configuration.shipping_option_code &&
        option.dig("carrier", "code") == CARRIER && matching_contract?(option, contracts: contracts) }
      unavailable! unless matching.one? && matching.sole.dig("requirements", "is_service_point_required") == true
      validate_printable!(matching.sole, kind) if printable
      weight = BigDecimal(@configuration.weight_grams)
      bounds = %w[min max].map do |bound|
        value = matching.sole.fetch("weight").fetch(bound)
        invalid! unless value.is_a?(Hash) && value["value"].is_a?(String) && value["value"].match?(/\A\d+(?:\.\d+)?\z/) && %w[g kg].include?(value["unit"])
        BigDecimal(value["value"]) * (value["unit"] == "kg" ? 1000 : 1)
      end
      unavailable! unless bounds.first <= weight && weight < bounds.last
      details = contracts[contract_details(matching.sole)["contract_id"]]
      details&.slice("id", "type", "state", "country_code")&.merge("carrier_code" => CARRIER)
    end

    # Extra purchase checks; preview compatibility alone never permits an announcement.
    def validate_printable!(option, kind)
      functions = option.fetch("functionalities")
      unavailable! unless functions["labelless"] == false &&
        functions["last_mile"] == (kind == "locker" ? "locker" : "service_point")
      fields = option.fetch("requirements").fetch("fields")
      unavailable! unless fields.is_a?(Array) && (fields - %w[to_email to_telephone]).empty?
      dimensions = option.fetch("max_dimensions")
      invalid! unless dimensions["unit"] == "cm"
      limits = %w[length width height].map do |axis|
        value = dimensions.fetch(axis)
        invalid! unless value.is_a?(String) && value.match?(/\A\d+(?:\.\d+)?\z/)
        BigDecimal(value)
      end
      actual = %w[length width height].map { |axis| BigDecimal(@configuration.parcel.fetch("dimensions").fetch(axis)) }.sort.reverse
      # Zero limits are incomplete, never proof of unlimited capacity.
      unless limits.all?(&:positive?)
        raise Preparation::Error.new("Les limites dimensionnelles du service sont incomplètes. Vérifiez leur compatibilité avec l’emballage avant création.", code: :manual_dimensions)
      end
      unavailable! unless actual.zip(limits.sort.reverse).all? { |value, max| value <= max }
    end

    def data!(response)
      invalid! unless response.is_a?(Hash) && response["data"].is_a?(Hash)
      response["data"]
    end

    def reference!(value)
      value = value.to_s if value.is_a?(Integer) && value > 0
      invalid! unless value.is_a?(String) && value.match?(/\A[A-Za-z0-9][A-Za-z0-9_.-]{0,79}\z/)
      value
    end

    def text!(value)
      invalid! unless value.is_a?(String) && value.strip.present? && value.length <= 200
      value
    end

    def invalid!
      raise Preparation::Error.new("Sendcloud a renvoyé des données de livraison incomplètes ou incohérentes.", code: :invalid_response), cause: nil
    end

    def unavailable!
      raise Preparation::Error.new("Ce point relais ou ce service n’est pas disponible pour le colis configuré. Relancez la recherche.", code: :service_unavailable), cause: nil
    end
  end
end
