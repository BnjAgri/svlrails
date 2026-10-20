# Transient guest input. Delivery::Preparation remains the address/service authority.
class CommercialCheckoutForm
  include ActiveModel::Model

  FIELDS = (Delivery::Request::FIELDS + %w[email promotion_code]).freeze
  attr_accessor(*FIELDS)

  validates :email, presence: { message: "Renseignez votre adresse e-mail." },
    format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true, message: "Vérifiez le format de votre adresse e-mail." },
    length: { maximum: 254, message: "Votre adresse e-mail est trop longue." }
  validate :validate_delivery
  validates :promotion_code, length: { maximum: 64, message: "Le code promotionnel est trop long." }

  def initialize(attributes = {})
    super({ mode: "relay", country_code: "FR" }.merge(attributes.to_h.symbolize_keys))
    FIELDS.each do |field|
      value = public_send(field)
      public_send("#{field}=", value.is_a?(String) ? value.strip : "")
    end
    self.email = email.downcase
  end

  def delivery_request
    Delivery::Request.new(FIELDS.intersection(Delivery::Request::FIELDS).index_with { |field| public_send(field) })
  end

  private

  def validate_delivery
    { first_name: "votre prénom", last_name: "votre nom", street: "votre adresse",
      postcode: "votre code postal", city: "votre commune" }.each do |field, label|
      value = public_send(field)
      errors.add(field, "Renseignez #{label}.") if value.blank?
      limit = field == :street ? 200 : 100
      errors.add(field, "Vérifiez #{label} : #{limit} caractères maximum.") if value.length > limit
    end
    errors.add(:postcode, "Le code postal doit comporter cinq chiffres.") if postcode.present? && !postcode.match?(/\A[0-9]{5}\z/)
    errors.add(:country_code, "Seule la France continentale est proposée. La Corse et l’outre-mer restent indisponibles.") unless country_code == "FR"
    errors.add(:mode, "La livraison à domicile est en préparation. Choisissez un Point Relais ou Locker.") unless mode == "relay"
    errors.add(:phone, "Le numéro de téléphone est trop long (30 caractères maximum).") if phone.length > 30
  end
end
