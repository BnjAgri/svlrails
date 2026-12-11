require "uri"

class NewsletterSubscription < ApplicationRecord
  ORDER_CONFIRMATION_TEXT = "Je souhaite recevoir par email les nouvelles de la ferme et les offres de Spiruline Ventoux Luberon.".freeze
  ORDER_CONFIRMATION_SOURCE = "confirmation_commande".freeze

  normalizes :email, with: ->(email) { email.strip.downcase }
  enum :status, { active: 0, withdrawn: 1 }
  validates :email, presence: true, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :consented_at, :consent_text, :consent_source, presence: true

  generates_token_for :unsubscribe do
    consented_at.utc.iso8601(6)
  end

  def self.subscribe_from_order!(email)
    consent = {
      status: :active, consented_at: Time.current, consent_text: ORDER_CONFIRMATION_TEXT,
      consent_source: ORDER_CONFIRMATION_SOURCE, withdrawn_at: nil
    }
    subscription = create_or_find_by!(email: email) { |record| record.assign_attributes(consent) }
    subscription.with_lock do
      subscription.update!(consent.merge(consented_at: Time.current)) if subscription.withdrawn?
    end
    subscription
  end

  def self.withdraw_from_token(token)
    transaction do
      subscription = lock.find_by_token_for(:unsubscribe, token)
      subscription.update!(status: :withdrawn, withdrawn_at: Time.current) if subscription&.active?
      subscription
    end
  end
end
