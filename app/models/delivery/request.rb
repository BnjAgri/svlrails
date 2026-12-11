require "digest"
require "json"

module Delivery
  class Request
    include ActiveModel::Model

    FIELDS = %w[mode first_name last_name phone country_code street postcode city].freeze
    POSTCODE_FORMAT = /\A[0-9]{5}\z/
    attr_accessor(*FIELDS)

    validates :mode, inclusion: { in: %w[relay home] }
    validates :first_name, :last_name, :street, :postcode, :city, presence: true
    validates :country_code, inclusion: { in: [ "FR" ] }
    validates :first_name, :last_name, :city, length: { maximum: 100 }
    validates :street, length: { maximum: 200 }
    validates :postcode, format: { with: POSTCODE_FORMAT }
    validates :phone, length: { maximum: 30 }

    def initialize(attributes = {})
      super({ mode: "relay", country_code: "FR" }.merge(attributes.to_h.symbolize_keys))
      FIELDS.each do |field|
        value = public_send(field)
        public_send("#{field}=", value.is_a?(String) ? value.strip : "")
      end
    end

    def attributes
      FIELDS.to_h { |field| [ field, public_send(field) ] }
    end

    def address_attributes
      attributes.slice("country_code", "street", "postcode", "city")
    end

    def fingerprint
      Digest::SHA256.hexdigest(JSON.generate(attributes))
    end
  end
end
