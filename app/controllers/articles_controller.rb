class ArticlesController < ApplicationController
  def index
    return redirect_to blog_path, status: :moved_permanently unless requested_path == blog_path

    articles = Article.published.includes(:user).order(published_at: :desc, id: :desc)
    featured, @articles = articles.partition(&:media_roundup?)
    @media_roundup = featured.first
  end

  def show
    @article = Article.published.includes(:user).find_by!(slug: params[:slug])
    path = helpers.public_article_path(@article)
    redirect_to path, status: :moved_permanently unless requested_path == path
  end

  def legacy
    @article = Article.published.includes(:user).find_by!(legacy_path: request.path_parameters.fetch(:legacy_path))
    path = helpers.public_article_path(@article)
    if requested_path == path
      render :show
    else
      redirect_to path, status: :moved_permanently
    end
  end

  private

  def requested_path
    request.original_fullpath.split("?", 2).first
  end
end
