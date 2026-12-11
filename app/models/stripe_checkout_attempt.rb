class StripeCheckoutAttempt < ApplicationRecord
  belongs_to :order
  belongs_to :previous_attempt, class_name: "StripeCheckoutAttempt", optional: true

  enum :status, { prepared: "prepared", creating: "creating", open: "open", completed: "completed",
    nonpayable: "nonpayable", review: "review" }, validate: true

  attr_readonly :order_id, :previous_attempt_id, :generation, :idempotency_key, :request_payload,
    :request_digest, :quote_digest, :builder_version, :api_version, :configuration_snapshot, :total_cents, :currency
  before_destroy :preserve_history

  validates :idempotency_key, :builder_version, :api_version, presence: true
  validates :request_digest, :quote_digest, format: { with: /\A[a-f0-9]{64}\z/ }
  validates :generation, numericality: { only_integer: true, greater_than: 0 }, uniqueness: { scope: :order_id }
  validates :total_cents, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: CommercialMoney::MAX_CENTS }
  validates :currency, inclusion: { in: [ "EUR" ] }
  validate :preserve_session_identity, on: :update

  private

  def preserve_session_identity
    if stripe_session_id_in_database.present? && will_save_change_to_stripe_session_id?
      errors.add(:stripe_session_id, "doit conserver la session de cette génération")
    end
    if first_sent_at_in_database.present? && will_save_change_to_first_sent_at?
      errors.add(:first_sent_at, "doit conserver le début de la fenêtre de reprise")
    end
  end

  def preserve_history
    errors.add(:base, "Une génération Stripe doit être conservée pour le rapprochement.")
    throw :abort
  end
end
