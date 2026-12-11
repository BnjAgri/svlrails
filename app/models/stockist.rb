class Stockist < ApplicationRecord
  normalizes :name, :address, :city, with: ->(value) { value.squish }
  normalizes :website_url, with: ->(value) { value.strip.presence }

  scope :visible, -> { where(visible: true) }

  validates :name, :address, :city, presence: true, length: { maximum: 255 }
  validates :latitude, numericality: { in: -90..90 }, allow_nil: true
  validates :longitude, numericality: { in: -180..180 }, allow_nil: true
  validate :coordinate_pair
  validate :http_website, if: -> { website_url.present? }

  def full_address
    "#{address} #{city}"
  end

  private

  def coordinate_pair
    return if latitude.nil? == longitude.nil?

    errors.add(latitude.nil? ? :latitude : :longitude, "doit être renseignée avec l’autre coordonnée")
  end

  def http_website
    uri = URI.parse(website_url)
    return if uri.is_a?(URI::HTTP) && uri.host.present? && uri.userinfo.nil?

    errors.add(:website_url, "doit être une adresse web HTTP ou HTTPS")
  rescue URI::InvalidURIError
    errors.add(:website_url, "doit être une adresse web HTTP ou HTTPS")
  end
end
