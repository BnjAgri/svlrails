class Article < ApplicationRecord
  belongs_to :user

  normalizes :slug, with: ->(slug) { slug.strip.downcase }

  validates :title, :slug, presence: true
  validates :slug, uniqueness: true, format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/,
    message: "must use lowercase letters, numbers, and hyphens" }
  validates :image_url, format: { with: /\Ahttps?:\/\/[^\s]+\z/, message: "must be an HTTP or HTTPS URL" }, allow_blank: true

  scope :published, -> { where("published_at <= ?", Time.current) }

  def published?
    published_at.present? && published_at <= Time.current
  end
end
