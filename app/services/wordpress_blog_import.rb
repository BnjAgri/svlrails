class WordpressBlogImport
  class Conflict < StandardError; end

  def initialize
    @entries = JSON.parse(Rails.root.join("db/blog_wordpress_2026_10_08.json").read)
  end

  def preview
    @entries.map do |entry|
      matches = matching_articles(entry)
      case
      when matches.empty?
        "#{entry.fetch('legacy_path')} — à importer (#{entry.fetch('publish') ? 'publié' : 'à relire'})"
      when matches.one? && imported?(matches.first, entry)
        "#{entry.fetch('legacy_path')} — déjà repris dans Rails (article #{matches.first.id})"
      else
        "#{entry.fetch('legacy_path')} — correspondance à vérifier (articles #{matches.map(&:id).join(', ')})"
      end
    end
  end

  def import!(admin:)
    Article.transaction do
      @entries.map do |entry|
        path = entry.fetch("legacy_path")
        matches = matching_articles(entry)
        if matches.one? && imported?(matches.first, entry)
          next "#{path} — article #{matches.first.id} déjà repris"
        end
        raise Conflict, "Correspondance Rails à vérifier pour #{path}" if matches.any?

        attributes = entry.except("publish")
        attributes["published_at"] = entry.fetch("wordpress_published_at") if entry.fetch("publish")
        article = Article.create!(attributes.merge(user: admin, html_content: true))
        "#{path} — article #{article.id} importé (#{article.published? ? 'publié' : 'à relire'})"
      end
    end
  end

  private

  def matching_articles(entry)
    Article.where(legacy_path: entry.fetch("legacy_path"))
      .or(Article.where(slug: entry.fetch("slug")))
      .or(Article.where("LOWER(TRIM(title)) = LOWER(?)", entry.fetch("title"))).to_a
  end

  def imported?(article, entry)
    article.legacy_path == entry.fetch("legacy_path") &&
      article.wordpress_published_at == Time.iso8601(entry.fetch("wordpress_published_at"))
  end
end
