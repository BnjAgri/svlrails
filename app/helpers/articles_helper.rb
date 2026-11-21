module ArticlesHelper
  LEGACY_ARTICLE_SUMMARIES = {
    Article::MEDIA_PATH => "Une sélection de reportages de La Provence et de France Bleu Vaucluse sur la ferme de Spiruline Ventoux Luberon.",
    "/spiruline-et-trail/" => "Un entretien sur le trail et la place de la spiruline dans le quotidien d’un coureur.",
    "/spiruline-et-cyclisme/" => "Un entretien avec Fred Reggiani sur le cyclisme et l’usage de la spiruline dans son équipe.",
    "/proteines-que-vous-apporte-vraiment-la-spiruline/" => "Un billet du producteur sur la teneur en protéines de la spiruline et sa place dans l’alimentation."
  }.freeze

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
    summary = LEGACY_ARTICLE_SUMMARIES[article.legacy_path]
    return summary if summary

    text = article.html_content? ? strip_tags(render_article_content(article)).squish : article.content.to_s
    truncate(text, length: 240, separator: " ")
  end

  def article_meta_description(article)
    truncate(article_excerpt(article).squish, length: 155, separator: " ").presence ||
      "#{article.title} | Spiruline Ventoux Luberon"
  end

  def article_publication_status(article)
    return "Published" if article.published?
    article.published_at.present? ? "Scheduled" : "Draft"
  end
end
