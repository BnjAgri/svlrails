class SitemapsController < ApplicationController
  def show
    @paths = [ root_path, composition_path, consumption_path, farm_path, questions_path, shop_path, blog_path, terms_path ]
    @paths << stockists_path if Stockist.visible.exists?
    @paths.concat(Product.publicly_visible.order(:slug).pluck(:slug).map { |slug| shop_product_path(slug:) })
    @paths.concat(Article.published.order(:slug).select(:slug, :legacy_path).map { |article| helpers.public_article_path(article) })
  end
end
