require "base64"

module Delivery
  class SendcloudConfiguration
    PARCEL_FIELDS = %w[shipping_option_code contract_mode contract_id weight_grams length_cm width_cm height_cm sender_street sender_postcode sender_city parcel_validation_reference].freeze
    attr_reader(*PARCEL_FIELDS)

    def self.load
      credentials = Rails.application.credentials
      read = ->(key) { ENV["SENDCLOUD_#{key.upcase}"].presence || credentials.dig(:sendcloud, key.to_sym) }
      new(public_key: read.call("public_key"), secret_key: read.call("secret_key"),
        **PARCEL_FIELDS.to_h { |field| [ field.to_sym, read.call(field) ] })
    end

    def initialize(public_key: nil, secret_key: nil, **parcel)
      @public_key, @secret_key = public_key, secret_key
      PARCEL_FIELDS.each { |field| instance_variable_set("@#{field}", parcel[field.to_sym].to_s) }
      @contract_mode = "direct" if @contract_mode.blank?
    end

    def configured?
      [ @public_key, @secret_key ].all? { |value| value.is_a?(String) && value.present? && !value.match?(/[\r\n]/) } && !@public_key.include?(":")
    end

    def parcel_configured?
      contract_configured? && [ weight_grams, length_cm, width_cm, height_cm ].all? { |value| value.match?(/\A[1-9]\d{0,6}\z/) } &&
        shipping_option_code.start_with?("mondial_relay:") && sender_postcode.match?(/\A\d{5}\z/) &&
        [ shipping_option_code, sender_street, sender_city, parcel_validation_reference ].all? { |value| value.present? && value.length <= 150 }
    end

    def contract_configured?
      # contract_id pins a personal contract only. In Sendcloud mode a non-null
      # option contract is identified through the authenticated Contracts list.
      (contract_mode == "direct" && contract_id.match?(/\A[1-9]\d{0,6}\z/)) ||
        (contract_mode == "sendcloud" && contract_id.empty?)
    end

    # Reuse account settings with the actual administrator parcel, never browser options.
    def with_parcel(parcel:, shipping_option_code:)
      dimensions = parcel.fetch("dimensions")
      self.class.new(public_key: @public_key, secret_key: @secret_key,
        **PARCEL_FIELDS.to_h { |field| [ field.to_sym, public_send(field) ] },
        shipping_option_code: shipping_option_code, weight_grams: parcel.fetch("weight").fetch("value"),
        length_cm: dimensions.fetch("length"), width_cm: dimensions.fetch("width"), height_cm: dimensions.fetch("height"))
    end

    def parcel
      { "weight" => { "value" => weight_grams, "unit" => "g" },
        "dimensions" => { "length" => length_cm, "width" => width_cm, "height" => height_cm, "unit" => "cm" } }
    end

    def sender_address
      { "country_code" => "FR", "postal_code" => sender_postcode, "city" => sender_city, "address_line_1" => sender_street }
    end

    def profile_reference
      data = { "parcel" => parcel, "sender" => sender_address, "option" => shipping_option_code,
        "contract" => contract_id, "contract_mode" => contract_mode, "validation" => parcel_validation_reference }
      digest = Digest::SHA256.hexdigest(JSON.generate(CommercialQuote.canonical(data)))
      "sendcloud:#{contract_id}:#{parcel_validation_reference}:#{digest}"
    end

    def authorization
      unless configured?
        raise Preparation::Error.new("La connexion Sendcloud n’est pas configurée. Aucun choix n’a été enregistré.", code: :not_configured)
      end
      "Basic #{Base64.strict_encode64("#{@public_key}:#{@secret_key}")}"
    end

    def inspect
      "#<Delivery::SendcloudConfiguration credentials=[FILTERED]>"
    end
  end
end
