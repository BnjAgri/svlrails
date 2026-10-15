class OrderItem < ApplicationRecord
  belongs_to :order
  belongs_to :product

  before_validation :capture_product_name, on: :create
  attr_readonly :product_name
  attr_readonly :product_sku, :discount_cents, :tax_rate_bps, :total_excl_tax_cents, :tax_cents

  validates :product_name, presence: true, on: :create
  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  # Store the applied price independently of subsequent product price changes.
  validates :unit_price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :product_id, uniqueness: { scope: :order_id }
  validate :validate_commercial_snapshot
  validate :preserve_commercial_line, on: :update

  def display_product_name
    product_name.presence || "#{product.name} (nom actuel du catalogue ; désignation historique non enregistrée)"
  end

  private

  def validate_commercial_snapshot
    values = [ product_sku, discount_cents, tax_rate_bps, total_excl_tax_cents, tax_cents ]
    return if values.all?(&:nil?)

    amounts = [ unit_price_cents, discount_cents, total_excl_tax_cents, tax_cents ]
    valid = product_sku.present? && quantity.is_a?(Integer) && quantity > 0 &&
      amounts.all? { |value| value.is_a?(Integer) && value.between?(0, CommercialMoney::MAX_CENTS) } &&
      tax_rate_bps.is_a?(Integer) && tax_rate_bps.between?(0, 10_000)
    unless valid && unit_price_cents * quantity <= CommercialMoney::MAX_CENTS &&
        discount_cents <= unit_price_cents * quantity && total_excl_tax_cents + tax_cents == unit_price_cents * quantity - discount_cents
      errors.add(:base, "Ventilation commerciale de ligne incomplète ou incohérente.")
    end
  end

  def preserve_commercial_line
    if product_sku_in_database.present? && %w[product_id order_id quantity unit_price_cents].any? { |key| will_save_change_to_attribute?(key) }
      errors.add(:base, "Une ligne commerciale historisée n’est pas modifiable.")
    end
  end

  def capture_product_name
    self.product_name = product&.name
  end
end
