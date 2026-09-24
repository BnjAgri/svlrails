class PricingRule < ApplicationRecord
  belongs_to :product, optional: true

  validates :min_quantity, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :min_amount_cents, :fixed_price_cents,
    numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validates :discount_percent,
    numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }, allow_nil: true
end
