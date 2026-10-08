class ArticlesController < ApplicationController
  def index
    @articles = Article.published.includes(:user).order(published_at: :desc, id: :desc)
  end

  def show
    @article = Article.published.includes(:user).find_by!(slug: params[:slug])
  end
end
