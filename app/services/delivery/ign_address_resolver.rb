module Delivery
  # Independent read-only resolver. No Sendcloud secrets or recipient names sent.
  # Conservative exact-address match; a geocoder score alone is never a proof.
  class IgnAddressResolver
    def initialize(http: HttpJson.new(service: :addresses))
      @http = http
    end

    def resolve(address:)
      unless address.is_a?(Hash) && address["country_code"] == "FR" &&
          %w[street postcode city].all? { |key| address[key].is_a?(String) && address[key].present? && address[key].length <= 200 } &&
          address["postcode"].match?(/\A\d{5}\z/)
        invalid!(:invalid_input)
      end
      data = @http.get("search", q: [ address["street"], address["postcode"], address["city"] ].join(" "),
        index: "address", type: "housenumber", postcode: address["postcode"], limit: 2, autocomplete: 0)
      unless data.is_a?(Hash) && data["type"] == "FeatureCollection" && data["features"].is_a?(Array) && data["features"].size <= 2
        invalid!(:invalid_response)
      end
      candidates = data["features"].filter_map do |feature|
        properties = feature["properties"] if feature.is_a?(Hash)
        next unless properties.is_a?(Hash) && properties["score"].is_a?(Numeric) && properties["score"] >= 0.85
        feature
      end
      invalid!(:no_reliable_candidate) if candidates.empty?
      invalid!(:ambiguous_candidates) unless candidates.one?
      candidate = candidates.sole
      found = candidate.fetch("properties")
      invalid!(:address_type) unless found["type"] == "housenumber"
      invalid!(:postcode_mismatch) unless found["postcode"] == address["postcode"]
      unless %w[name city id citycode context].all? { |key| found[key].is_a?(String) && found[key].present? && found[key].length <= 200 }
        invalid!(:missing_address_properties)
      end
      invalid!(:street_mismatch) unless normalized(found["name"]) == normalized(address["street"])
      invalid!(:city_mismatch) unless normalized(found["city"]) == normalized(address["city"])
      # Department comes from IGN's resolved administrative context, not postcode.
      department = found["context"].split(",").first
      invalid!(:department_mismatch) unless department&.match?(/\A(?:\d{2,3}|2[AB])\z/) && found["citycode"].start_with?(department)
      result = { "country_code" => "FR", "department_code" => department, "street" => found["name"],
        "postcode" => found["postcode"], "city" => found["city"], "reference" => "ign:#{found['id']}",
        "source" => "ign-geoplateforme", "verified" => true, "simulated" => false }
      geometry = candidate["geometry"]
      if geometry.is_a?(Hash) && geometry["type"] == "Point" && geometry["coordinates"].is_a?(Array)
        longitude, latitude = geometry.fetch("coordinates")
        position = MapPosition.read("latitude" => latitude, "longitude" => longitude)
        result["position"] = position if position
      end
      result
    end

    private

    def normalized(value)
      I18n.transliterate(value).downcase.gsub(/[^a-z0-9]/, "")
    end

    def invalid!(reason)
      raise Preparation::Error.new("L’adresse est introuvable ou ambiguë. Vérifiez le numéro, la rue, le code postal et la commune.",
        code: :invalid_address, reason: reason), cause: nil
    end
  end
end
