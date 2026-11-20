class ArticlesController < ApplicationController
  def index
    articles = Article.published.includes(:user).order(published_at: :desc, id: :desc)
    featured, @articles = articles.partition(&:media_roundup?)
    @media_roundup = featured.first
  end

  def show
    @article = Article.published.includes(:user).find_by!(slug: params[:slug])
    redirect_to @article.legacy_path, status: :moved_permanently if @article.media_roundup?
  end

  def legacy
    @article = Article.published.includes(:user).find_by!(legacy_path: request.path_parameters.fetch(:legacy_path))
    if @article.media_roundup?
      render :show
    else
      redirect_to blog_article_path(slug: @article.slug), status: :moved_permanently
    end
  end
end
