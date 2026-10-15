require "uri"

# Confirmed-use ledger, prepared for a future payment integration. No current writer.
class PromotionCodeRedemption < ApplicationRecord
  belongs_to :promotion_code
  belongs_to :order

  normalizes :customer_email, with: ->(value) { value.strip.downcase }
  attr_readonly :promotion_code_id, :order_id, :customer_email, :discount_cents, :promotion_snapshot, :confirmed_at
  before_destroy :preserve_history

  validates :customer_email, :confirmed_at, presence: true
  validates :customer_email, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :discount_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 2_147_483_647 }
  validates :order_id, uniqueness: true
  validate :snapshot_is_present

  private

  def snapshot_is_present
    keys = %w[code currency discount_percent fixed_amount_cents minimum_subtotal_cents max_uses once_per_customer starts_at ends_at]
    unless promotion_snapshot.is_a?(Hash) && (keys - promotion_snapshot.keys).empty? &&
        promotion_snapshot["code"].present? && promotion_snapshot["currency"] == "EUR"
      errors.add(:promotion_snapshot, "doit contenir le code historique et la devise EUR")
    end
  end

  def preserve_history
    errors.add(:base, "Une utilisation confirmée doit être conservée.")
    throw :abort
  end
end
