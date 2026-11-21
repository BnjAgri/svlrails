module ArticlesHelper
  LEGACY_ARTICLE_SUMMARIES = {
    Article::MEDIA_PATH => "Une sélection de reportages de La Provence et de France Bleu Vaucluse sur la ferme de Spiruline Ventoux Luberon.",
    "/spiruline-et-trail/" => "Stéphane Noel témoigne de son parcours en trail et raconte comment il utilise la spiruline lors de ses entraînements et de ses courses.",
    "/spiruline-et-cyclisme/" => "Fred Reggiani témoigne de son expérience du cyclisme et de l’usage de la spiruline au sein de l’équipe Poli Look.",
    "/proteines-que-vous-apporte-vraiment-la-spiruline/" => "Un billet du producteur sur la teneur en protéines de la spiruline et sa place dans l’alimentation."
  }.freeze

  HISTORICAL_INTERVIEW_ATTRIBUTIONS = {
    "/spiruline-et-trail/" => "L’intertitre et l’introduction font partie de la présentation de SVL. Les propos de Stéphane Noel figurent entre guillemets.",
    "/spiruline-et-cyclisme/" => "L’intertitre, l’introduction et les questions relèvent de la rédaction de SVL. Les réponses à la première personne sont celles de Fred Reggiani."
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

  def historical_interview_attribution(article)
    HISTORICAL_INTERVIEW_ATTRIBUTIONS[article.legacy_path]
  end

  def article_publication_status(article)
    return "Published" if article.published?
    article.published_at.present? ? "Scheduled" : "Draft"
  end
end
