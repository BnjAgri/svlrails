module ArticlesHelper
  def public_article_path(article)
    article.media_roundup? ? article.legacy_path : blog_article_path(slug: article.slug)
  end

  def article_author(article)
    article.legacy_path.present? ? "Spiruline Ventoux Luberon" : article.user.first_name.presence
  end

  def render_article_content(article)
    if article.html_content?
      sanitize article.content, tags: %w[p br h2 h3 strong em ul ol li blockquote a time], attributes: %w[href datetime]
    else
      simple_format(h(article.content))
    end
  end

  def article_excerpt(article)
    text = article.html_content? ? strip_tags(render_article_content(article)).squish : article.content.to_s
    truncate(text, length: 240, separator: " ")
  end

  def article_publication_status(article)
    return "Published" if article.published?
    article.published_at.present? ? "Scheduled" : "Draft"
  end
end
