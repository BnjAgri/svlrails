require "uri"

# All business writes go through PromotionReservations, under PostgreSQL row locks.
class PromotionReservation < ApplicationRecord
  belongs_to :promotion_code
  belongs_to :order
  belongs_to :promotion_code_redemption, optional: true

  enum :status, { held: "held", confirmed: "confirmed", released: "released", review: "review" }, validate: true
  scope :blocking, -> { where(status: %w[held review]) }
  scope :due_for_check, ->(at = Time.current) { blocking.where(check_after: ..at) }

  normalizes :customer_email, with: ->(value) { value.strip.downcase }
  attr_readonly :promotion_code_id, :order_id, :customer_email, :discount_cents, :promotion_snapshot, :held_at
  before_destroy :preserve_history

  validates :customer_email, :held_at, presence: true
  validates :customer_email, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :discount_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: CommercialMoney::MAX_CENTS }
  validates :order_id, uniqueness: true
  validate :complete_snapshot

  private

  def complete_snapshot
    keys = %w[code currency discount_percent fixed_amount_cents minimum_subtotal_cents max_uses once_per_customer starts_at ends_at]
    unless promotion_snapshot.is_a?(Hash) && (keys - promotion_snapshot.keys).empty? &&
        promotion_snapshot["code"].present? && promotion_snapshot["currency"] == "EUR"
      errors.add(:promotion_snapshot, "doit conserver les conditions commerciales")
    end
  end

  def preserve_history
    errors.add(:base, "Une réservation doit être conservée pour le rapprochement.")
    throw :abort
  end
end
