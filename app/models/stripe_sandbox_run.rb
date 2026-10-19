# Technical records only. Never copy them into an accounting database.
class StripeSandboxRun < ApplicationRecord
  belongs_to :order, optional: true
  belongs_to :product
  belongs_to :promotion_code
  has_many :stripe_sandbox_notifications, dependent: :restrict_with_exception

  attr_readonly :reference, :product_id, :promotion_code_id, :account_id, :key_fingerprint, :operator_confirmed_at

  def email
    "#{reference.downcase}@example.invalid"
  end

  def identity
    attributes.slice("reference", "order_id", "product_id", "promotion_code_id", "account_id", "key_fingerprint", "operator_confirmed_at")
      .merge("operator_confirmed_at" => operator_confirmed_at.utc.iso8601(6))
  end

  def seal!
    self.provenance = self.class.verifier.generate(identity, purpose: "stripe-sandbox-21ob2")
    save!
  end

  def proven?
    self.class.verifier.verified(provenance, purpose: "stripe-sandbox-21ob2") == identity
  end

  def self.verifier
    Rails.application.message_verifier("stripe-sandbox-21ob2")
  end
end
