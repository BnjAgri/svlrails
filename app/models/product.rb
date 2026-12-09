require "uri"

class Product < ApplicationRecord
  SPIRATHLON_SKU = "SVL-SPIRATHLON-110"
  PAILLETTES_LOT_SKU = "SVL-PAIL-S100"
  PAILLETTES_LOT_QUANTITY = 10
  PAILLETTES_LOT_PRICE_CENTS = 15_000
  PAILLETTES_LOYALTY_QUANTITY = 4
  PAILLETTES_LOYALTY_PRICE_CENTS = 6_600

  has_many :order_items, dependent: :restrict_with_error
  has_many :pricing_rules, dependent: :destroy

  before_validation :assign_sku, on: :create

  scope :publicly_visible, -> { where(active: true) }
  scope :purchasable, -> { publicly_visible.where(temporarily_unavailable: false) }

  validates :name, :slug, :price_cents, presence: true
  validates :slug, uniqueness: true
  validates :slug, format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/ }
  validates :sku, uniqueness: true, allow_nil: true
  validates :sku, presence: true, if: -> { new_record? || sku_changed? }
  # Selling price including tax, in integer euro cents.
  validates :price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :net_weight_grams, :shipping_weight_grams,
    numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :temporarily_unavailable, inclusion: { in: [ true, false ] }
  validates :active, inclusion: { in: [ true, false ] }
  validate :shipping_weight_covers_net_weight
  validate :https_image_url

  def purchasable?
    active? && !temporarily_unavailable?
  end

  def self.paillettes_loyalty_lot?(sku:, quantity:)
    sku == PAILLETTES_LOT_SKU && quantity == PAILLETTES_LOYALTY_QUANTITY
  end

  # Shared by the indicative cart and the trusted quote engine.
  def self.quantity_discount_cents(sku:, quantity:, unit_price_cents:)
    return 0 unless sku == PAILLETTES_LOT_SKU

    if paillettes_loyalty_lot?(sku: sku, quantity: quantity)
      return [ unit_price_cents * quantity - PAILLETTES_LOYALTY_PRICE_CENTS, 0 ].max
    end

    lots = quantity / PAILLETTES_LOT_QUANTITY
    lots * [ unit_price_cents * PAILLETTES_LOT_QUANTITY - PAILLETTES_LOT_PRICE_CENTS, 0 ].max
  end

  def quantity_discount_cents(quantity)
    self.class.quantity_discount_cents(sku: sku, quantity: quantity, unit_price_cents: price_cents)
  end

  private

  def assign_sku
    self.sku = slug.to_s.upcase if sku.blank?
  end

  def shipping_weight_covers_net_weight
    if net_weight_grams && shipping_weight_grams && shipping_weight_grams < net_weight_grams
      errors.add(:shipping_weight_grams, "doit être au moins égal au poids net")
    end
  end

  def https_image_url
    return if image_url.blank?

    uri = URI.parse(image_url)
    unless uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil?
      errors.add(:image_url, "doit être une URL HTTPS sans identifiants")
    end
  rescue URI::InvalidURIError
    errors.add(:image_url, "doit être une URL HTTPS valide")
  end
end
