class PromotionCode < ApplicationRecord
  has_many :redemptions, class_name: "PromotionCodeRedemption", dependent: :restrict_with_error
  has_many :reservations, class_name: "PromotionReservation", dependent: :restrict_with_error

  normalizes :code, with: ->(value) { value.strip.upcase }

  validates :code, presence: true, uniqueness: { case_sensitive: false }, length: { maximum: 64 },
    format: { with: /\A[A-Z0-9][A-Z0-9_-]*\z/, message: "doit contenir des lettres, chiffres, tirets ou underscores" }
  validates :discount_percent, numericality: { greater_than: 0, less_than_or_equal_to: 100 }, allow_nil: true
  validates :fixed_amount_cents, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 2_147_483_647 }, allow_nil: true
  validates :minimum_subtotal_cents,
    numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 2_147_483_647 }, allow_nil: true
  validates :max_uses, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 2_147_483_647 }, allow_nil: true
  validates :active, :once_per_customer, inclusion: { in: [ true, false ] }
  validate :exactly_one_discount
  validate :valid_period

  def commercial_snapshot
    {
      "code" => code, "currency" => "EUR", "discount_percent" => discount_percent&.to_s("F"),
      "fixed_amount_cents" => fixed_amount_cents, "minimum_subtotal_cents" => minimum_subtotal_cents,
      "max_uses" => max_uses, "once_per_customer" => once_per_customer,
      "starts_at" => starts_at&.iso8601(6), "ends_at" => ends_at&.iso8601(6)
    }
  end

  private

  def exactly_one_discount
    if discount_percent.nil? == fixed_amount_cents.nil?
      errors.add(:base, "Renseignez un pourcentage OU un montant fixe, exclusivement.")
    end
  end

  def valid_period
    %i[starts_at ends_at].each do |attribute|
      if public_send("#{attribute}_before_type_cast").present? && public_send(attribute).nil?
        errors.add(attribute, "doit être une date valide")
      end
    end
    errors.add(:ends_at, "doit suivre la date de début") if starts_at && ends_at && ends_at <= starts_at
  end
end
