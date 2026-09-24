class Product < ApplicationRecord
  has_many :pricing_rules, dependent: :destroy

  validates :name, :slug, :price_cents, presence: true
  validates :slug, uniqueness: true
  validates :price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
