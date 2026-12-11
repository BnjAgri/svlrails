require "base64"

module Delivery
  class SendcloudConfiguration
    RELAY_OPTION = "mondial_relay:service_point,dualapi/size=l,c2c".freeze
    HOME_OPTION = "mondial_relay:home_domestic,dualapi/c2c".freeze
    LOCKER_OPTION = "mondial_relay:locker_delivery,dualapi".freeze
    PARCEL_FIELDS = %w[shipping_option_code contract_mode contract_id weight_grams length_cm width_cm height_cm sender_street sender_postcode sender_city parcel_validation_reference].freeze
    attr_reader(*PARCEL_FIELDS)
    attr_reader :home_shipping_option_code, :locker_shipping_option_code

    def self.picker_public_key
      key = ENV["SENDCLOUD_PUBLIC_KEY"].presence || Rails.application.credentials.dig(:sendcloud, :public_key)
      key if key.is_a?(String) && key.match?(/\A[A-Za-z0-9_-]+\z/)
    end

    def self.load
      credentials = Rails.application.credentials
      read = ->(key) { ENV["SENDCLOUD_#{key.upcase}"].presence || credentials.dig(:sendcloud, key.to_sym) }
      fields = PARCEL_FIELDS.to_h { |field| [ field.to_sym, read.call(field) ] }
      fields[:shipping_option_code] ||= RELAY_OPTION
      fields[:contract_mode] ||= "sendcloud"
      new(public_key: read.call("public_key"), secret_key: read.call("secret_key"),
        home_shipping_option_code: read.call("home_shipping_option_code") || HOME_OPTION,
        locker_shipping_option_code: read.call("locker_shipping_option_code") || LOCKER_OPTION, **fields)
    end

    def initialize(public_key: nil, secret_key: nil, home_shipping_option_code: HOME_OPTION, locker_shipping_option_code: LOCKER_OPTION, **parcel)
      @public_key, @secret_key = public_key, secret_key
      @home_shipping_option_code = home_shipping_option_code.to_s
      @locker_shipping_option_code = locker_shipping_option_code.to_s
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

    def parcel
      { "weight" => { "value" => weight_grams, "unit" => "g" },
        "dimensions" => { "length" => length_cm, "width" => width_cm, "height" => height_cm, "unit" => "cm" } }
    end

    def sender_address
      { "country_code" => "FR", "postal_code" => sender_postcode, "city" => sender_city, "address_line_1" => sender_street }
    end

    def profile_reference
      data = { "parcel" => parcel, "sender" => sender_address, "option" => shipping_option_code,
        "contract" => contract_id, "contract_mode" => contract_mode, "validation" => parcel_validation_reference,
        "home_option" => home_shipping_option_code, "locker_option" => locker_shipping_option_code }
      digest = Digest::SHA256.hexdigest(JSON.generate(CommercialQuote.canonical(data)))
      "sendcloud:#{contract_id}:#{parcel_validation_reference}:#{digest}"
    end

    # Keep credentials private while deriving a basket parcel from server data.
    def with_parcel(parcel:, reference:)
      fields = PARCEL_FIELDS.to_h { |field| [ field.to_sym, public_send(field) ] }
      fields.merge!(weight_grams: parcel.fetch("weight").fetch("value"),
        **%w[length width height].to_h { |field| [ "#{field}_cm".to_sym, parcel.fetch("dimensions").fetch(field) ] },
        parcel_validation_reference: reference)
      self.class.new(public_key: @public_key, secret_key: @secret_key,
        home_shipping_option_code: home_shipping_option_code, locker_shipping_option_code: locker_shipping_option_code, **fields)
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
