class OrderItem < ApplicationRecord
  belongs_to :order
  belongs_to :product

  before_validation :capture_product_name, on: :create
  attr_readonly :product_name

  validates :product_name, presence: true, on: :create
  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  # Store the applied price independently of subsequent product price changes.
  validates :unit_price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :product_id, uniqueness: { scope: :order_id }

  def display_product_name
    product_name.presence || "#{product.name} (nom actuel du catalogue ; désignation historique non enregistrée)"
  end

  private

  def capture_product_name
    self.product_name = product&.name
  end
end
