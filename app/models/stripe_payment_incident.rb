class StripePaymentIncident < ApplicationRecord
  belongs_to :order

  validates :stripe_event_id, :event_type, :checkout_session_id, :currency, presence: true
  validates :stripe_event_id, uniqueness: true
  validates :amount_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  scope :unresolved, -> { where(resolved_at: nil) }
end
