module ArticlesHelper
  def article_publication_status(article)
    return "Published" if article.published?
    article.published_at.present? ? "Scheduled" : "Draft"
  end
end
