module Admin
  class ArticlesController < BaseController
    before_action :set_article, only: [ :show, :edit, :update, :destroy, :publish, :unpublish ]

    def index
      @articles = Article.includes(:user).order(created_at: :desc, id: :desc)
    end

    def show
    end

    def new
      @article = Article.new
    end

    def create
      @article = Article.new(article_params)
      @article.user = current_user
      if @article.save
        redirect_to admin_article_path(@article), notice: "Article created.", status: :see_other
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @article.update(article_params)
        redirect_to admin_article_path(@article), notice: "Article updated.", status: :see_other
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @article.destroy!
      redirect_to admin_articles_path, notice: "Article deleted.", status: :see_other
    end

    def publish
      if @article.stockists_archive?
        return redirect_to admin_article_path(@article), alert: "L’ancien billet des revendeurs reste en brouillon.", status: :see_other
      end

      @article.with_lock do
        @article.update!(published_at: @article.wordpress_published_at || Time.current) unless @article.published?
      end
      redirect_to admin_article_path(@article), notice: "Article published.", status: :see_other
    end

    def unpublish
      @article.update!(published_at: nil)
      redirect_to admin_article_path(@article), notice: "Article unpublished.", status: :see_other
    end

    private

    def set_article
      @article = Article.find(params[:id])
    end

    def article_params
      params.require(:article).permit(:title, :slug, :content, :image_url, :published_at, :html_content)
    end
  end
end
