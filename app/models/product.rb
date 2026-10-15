require "uri"

class Product < ApplicationRecord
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

  private

  def assign_sku
    self.sku = slug.to_s.upcase if sku.blank?
  end

  def shipping_weight_covers_net_weight
    if net_weight_grams && shipping_weight_grams && shipping_weight_grams < net_weight_grams
      errors.add(:shipping_weight_grams, "must be at least the net weight")
    end
  end

  def https_image_url
    return if image_url.blank?

    uri = URI.parse(image_url)
    unless uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil?
      errors.add(:image_url, "must be an HTTPS URL without credentials")
    end
  rescue URI::InvalidURIError
    errors.add(:image_url, "must be a valid HTTPS URL")
  end
end
