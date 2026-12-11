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

  def draft_fields
    limits = { "email" => 254, "street" => 200, "phone" => 30, "promotion_code" => 64 }
    FIELDS.to_h { |field| [ field, public_send(field).first(limits.fetch(field, 100)) ] }
  end

  def complete_from_profile(user)
    { email: user.email, first_name: user.first_name, last_name: user.last_name,
      street: user.address, postcode: user.postcode, city: user.city }.each do |field, value|
      public_send("#{field}=", value) if public_send(field).blank? && value.present?
    end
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
    errors.add(:country_code, "Seule la France métropolitaine, Corse comprise, est proposée.") unless country_code == "FR"
    errors.add(:mode, "Choisissez Point Relais / Locker ou domicile.") unless %w[relay home].include?(mode)
    errors.add(:phone, "Le numéro de téléphone est trop long (30 caractères maximum).") if phone.length > 30
  end
end
