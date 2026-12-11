require "json"
require "digest"

# Value object only: never saves snapshots. The future transaction must coordinate
# Order, its items, CheckoutAttempt and promotion reservations.
class CommercialQuote
  attr_reader :data, :canonical_json, :quote_digest

  def self.canonical(value)
    case value
    when Hash
      unless value.keys.all? { |key| key.is_a?(String) || key.is_a?(Symbol) } && value.keys.map(&:to_s).uniq.size == value.size
        raise ArgumentError, "Clés de données ambiguës."
      end
      value.to_h { |key, item| [ key.to_s, canonical(item) ] }.sort.to_h
    when Array
      value.map { |item| canonical(item) }
    when String, Integer, TrueClass, FalseClass, NilClass
      value.dup
    else
      raise ArgumentError, "Valeur non canonique : #{value.class}."
    end
  end

  def self.deep_freeze(value)
    case value
    when Hash
      value.each { |key, item| deep_freeze(key); deep_freeze(item) }
    when Array
      value.each { |item| deep_freeze(item) }
    end
    value.freeze
  end

  def initialize(data)
    @data = self.class.deep_freeze(self.class.canonical(data))
    @canonical_json = JSON.generate(@data).freeze
    @quote_digest = Digest::SHA256.hexdigest(@canonical_json).freeze
    freeze
  end

  def amount_payable?
    data.fetch("payment").fetch("amount_status") == "eligible_amount"
  end

  def order_attributes
    self.class.deep_freeze(data.fetch("totals").slice("subtotal_cents", "discount_cents", "shipping_cents", "total_cents").merge(
      "commercial_version" => data.fetch("algorithm_version"), "currency" => "EUR",
      "pricing_policy_version" => data.fetch("policy").fetch("version"), "quote_digest" => quote_digest,
      "fiscal_snapshot" => data.fetch("fiscal"), "promotion_snapshot" => data.fetch("promotion"),
      "delivery_snapshot" => data.fetch("delivery"), "tax_breakdown" => data.fetch("tax_breakdown")))
  end

  def item_attributes
    self.class.deep_freeze(data.fetch("lines").map do |line|
      line.slice("product_id", "quantity", "unit_price_cents", "discount_cents", "tax_rate_bps", "total_excl_tax_cents", "tax_cents")
        .merge("product_sku" => line.fetch("sku"))
    end)
  end
end
