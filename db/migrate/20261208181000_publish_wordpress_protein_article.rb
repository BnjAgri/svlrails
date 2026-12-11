require "digest"

class PublishWordpressProteinArticle < ActiveRecord::Migration[8.1]
  APPROVED_CONTENT = "c4a5ab42db63222127393a4acddb2f366415d614f0966aa482e4e30d9915decf"
  HISTORICAL_DATE = Time.utc(2022, 1, 21, 15, 50, 40)

  def up
    articles = Class.new(ActiveRecord::Base) { self.table_name = "articles" }
    draft = articles.where(legacy_path: "/proteines-que-vous-apporte-vraiment-la-spiruline/",
      title: "Protéines, que vous apporte vraiment la spiruline ?", wordpress_published_at: HISTORICAL_DATE,
      published_at: nil, html_content: true)
    content = draft.pick(:content)
    return unless content && Digest::SHA256.hexdigest(content) == APPROVED_CONTENT

    draft.where(content: content).update_all(published_at: HISTORICAL_DATE)
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
