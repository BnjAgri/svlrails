class Article < ApplicationRecord
  MEDIA_PATH = "/dans-les-medias/"
  STOCKISTS_PATH = "/2420-2/"
  LEGACY_PATHS = [ MEDIA_PATH, "/spiruline-et-trail/", "/spiruline-et-cyclisme/",
    "/proteines-que-vous-apporte-vraiment-la-spiruline/", STOCKISTS_PATH ].freeze

  belongs_to :user

  normalizes :slug, with: ->(slug) { slug.strip.downcase }

  validates :title, :slug, presence: true
  validates :slug, uniqueness: true, format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/,
    message: "must use lowercase letters, numbers, and hyphens" }
  validates :legacy_path, uniqueness: true, inclusion: { in: LEGACY_PATHS }, allow_nil: true
  validates :published_at, absence: { message: "doit rester vide pour l’ancien billet des revendeurs" }, if: :stockists_archive?
  validates :image_url, format: {
    with: %r{\A(?:https?://[^\s]+|/wp-content/uploads/\d{4}/\d{2}/[\w.-]+\.jpg)\z},
    message: "must be an HTTP or HTTPS URL or a local WordPress image"
  }, allow_blank: true

  scope :published, -> { where("published_at <= ? AND legacy_path IS DISTINCT FROM ?", Time.current, STOCKISTS_PATH) }

  def published?
    published_at.present? && published_at <= Time.current
  end

  def media_roundup?
    legacy_path == MEDIA_PATH
  end

  def stockists_archive?
    legacy_path == STOCKISTS_PATH
  end
end
