require "bigdecimal"

module Delivery
  # Consultation only: no selection tokens, validated profile or business writes.
  class SendcloudParcelDiagnostic
    PROFILE_NAME = "DUO_POTS_250G"
    REQUIRED_FIELDS = %w[to_email to_telephone length width height].freeze

    def self.profile
      CommercialQuote.deep_freeze(YAML.safe_load_file(Rails.root.join("config/delivery_diagnostic_profiles.yml")).fetch(PROFILE_NAME))
    end

    def initialize(configuration: SendcloudConfiguration.load, shipping: nil)
      @shipping = shipping || HttpJson.new(service: :shipping, authorization: configuration.authorization)
    end

    def call(from_postcode:, from_city:, to_postcode:, to_city:)
      origin = address!(from_postcode, from_city)
      destination = address!(to_postcode, to_city)
      response = @shipping.post("shipping-options", {
        "from_address" => origin, "to_address" => destination,
        "parcels" => [ self.class.profile.fetch("parcel") ],
        "carrier_code" => SendcloudRelay::CARRIER, "calculate_quotes" => false
      })
      invalid! unless response.is_a?(Hash) && response.key?("data") &&
        (response["data"].nil? || (response["data"].is_a?(Array) && response["data"].size <= 100))
      options = response["data"]&.map { |option| summarize(option) }
      { "profile" => PROFILE_NAME, "profile_status" => "provisional", "diagnostics_only" => true,
        "parcel" => self.class.profile.fetch("parcel"), "from_address" => origin, "to_address" => destination,
        "options_need_context" => response["data"].nil?, "shipping_options" => options,
        "eligibility_verified" => false, "commercial_selection_enabled" => false,
        "remaining_checks" => %w[measured_packaged_weight measured_external_dimensions packaging_and_contents_acceptance
          carrier_conditions sender_street recipient_street service_point_selection_and_availability] }
    rescue KeyError, TypeError, ArgumentError
      invalid!
    end

    private

    def address!(postcode, city)
      unless postcode.is_a?(String) && postcode.match?(/\A\d{5}\z/) && city.is_a?(String) &&
          city.strip.present? && city.length <= 100 && !city.match?(/[[:cntrl:]]/)
        raise Preparation::Error.new("Le diagnostic exige les codes postaux et communes de départ et de destination.", code: :diagnostic_route_missing), cause: nil
      end
      { "country_code" => "FR", "postal_code" => postcode, "city" => city }
    end

    def summarize(option)
      invalid! unless option.is_a?(Hash) && option["carrier"].is_a?(Hash) && option["carrier"]["code"] == SendcloudRelay::CARRIER
      code = option.fetch("code")
      invalid! unless code.is_a?(String) && code.match?(/\Amondial_relay:[A-Za-z0-9_.,=+\/:\-]{1,180}\z/)
      requirements = option.fetch("requirements")
      functionalities = option.fetch("functionalities")
      invalid! unless requirements.is_a?(Hash) && functionalities.is_a?(Hash)
      fields = requirements.fetch("fields")
      invalid! unless fields.is_a?(Array) && (fields - REQUIRED_FIELDS).empty?
      required_point = boolean_or_nil!(requirements["is_service_point_required"])
      direct_only = boolean_or_nil!(functionalities["direct_contract_only"])
      last_mile = functionalities["last_mile"]
      invalid! unless last_mile.nil? || %w[home_delivery service_point mailbox locker locker_or_service_point].include?(last_mile)
      bounds = option.fetch("weight")
      invalid! unless bounds.is_a?(Hash)
      weight = %w[min max].to_h { |key| [ key, measurement!(bounds.fetch(key), %w[g kg]) ] }
      min, max = weight.values.map { |value| grams(value) }
      invalid! unless min < max
      parcel = self.class.profile.fetch("parcel")
      simulated_weight = grams(parcel.fetch("weight"))
      dimensions = option["max_dimensions"]
      invalid! unless dimensions.nil? || dimensions.is_a?(Hash)
      limits = dimensions && %w[length width height].to_h do |key|
        [ key, measurement!({ "value" => dimensions.fetch(key), "unit" => dimensions.fetch("unit") }, %w[cm mm m]) ]
      end
      dimension_match = if limits && limits.values.all? { |limit| BigDecimal(limit["value"]).positive? }
        factors = { "cm" => 1, "mm" => 0.1, "m" => 100 }
        maxima = limits.values.map { |limit| BigDecimal(limit["value"]) * factors.fetch(limit["unit"]) }.sort
        actual_dimensions = %w[length width height].map { |key| BigDecimal(parcel.fetch("dimensions").fetch(key)) }.sort
        actual_dimensions.zip(maxima).all? { |actual, maximum| actual <= maximum }
      end
      { "code" => code, "returned_for_simulation" => true, "weight_range" => weight,
        "weight_compatible" => min <= simulated_weight && simulated_weight < max, "max_dimensions" => limits,
        "dimensions_compatible" => dimension_match, "last_mile" => last_mile,
        "service_point_required" => required_point, "required_fields" => fields,
        "direct_contract_only" => direct_only }.merge(contract_summary(option))
    end

    def contract_summary(option)
      contract = option["contract"]
      status = if !option.key?("contract")
        "missing"
      elsif contract.nil?
        "null"
      elsif contract.is_a?(Hash) && contract["id"].is_a?(Integer) && contract["id"].positive? &&
          (!contract.key?("carrier_code") || contract["carrier_code"] == SendcloudRelay::CARRIER)
        "present"
      else
        "invalid"
      end
      { "contract_status" => status, "contract_id" => status == "present" ? contract["id"] : nil }
    end

    def measurement!(value, units)
      invalid! unless value.is_a?(Hash) && value["value"].is_a?(String) &&
        value["value"].match?(/\A\d{1,8}(?:\.\d{1,8})?\z/) && units.include?(value["unit"])
      value.slice("value", "unit")
    end

    def grams(value)
      BigDecimal(value["value"]) * (value["unit"] == "kg" ? 1000 : 1)
    end

    def boolean_or_nil!(value)
      invalid! unless value.nil? || value == true || value == false
      value
    end

    def invalid!
      raise Preparation::Error.new("Le diagnostic Sendcloud a reçu des données incomplètes ou incohérentes.", code: :invalid_response), cause: nil
    end
  end
end
