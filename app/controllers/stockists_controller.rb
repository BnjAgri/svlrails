class StockistsController < ApplicationController
  layout "public"

  MARKET = {
    name: "Spiruline Ventoux Luberon — Marché de Pernes-les-Fontaines",
    address: "287 quai de Verdun, 84210 Pernes-les-Fontaines",
    hours: "Tous les samedis de 8 h à 12 h 30",
    # Repère officiel du marché publié par l’office de tourisme, à distinguer de l’étal.
    coordinates: [ 5.055401, 43.998402 ].freeze,
    market: true
  }.freeze

  def index
    stockists = Stockist.visible.sort_by do |stockist|
      [ I18n.transliterate(stockist.city).downcase, I18n.transliterate(stockist.name).downcase, stockist.id ]
    end
    @stockists_by_city = stockists.group_by { |stockist| I18n.transliterate(stockist.city).downcase }
    @mapbox_token = ENV["MAPBOX_ACCESS_TOKEN"].to_s.strip
    @market = MARKET.merge(directions_url: helpers.stockist_directions_url(MARKET.fetch(:coordinates).reverse.join(",")))
    retailer_points = stockists.filter_map do |stockist|
      next unless stockist.latitude && stockist.longitude

      { coordinates: [ stockist.longitude.to_f, stockist.latitude.to_f ], name: stockist.name }
    end
    @map_points = [ @market, *retailer_points ]
  end

  def legacy
    # Visibility can change again if the last confirmed location is hidden.
    response.headers["Cache-Control"] = "no-store"
    if Stockist.visible.exists?
      redirect_to stockists_path, status: :moved_permanently
    elsif (article = Article.published.find_by(legacy_path: Article::STOCKISTS_PATH))
      redirect_to blog_article_path(slug: article.slug), status: :moved_permanently
    else
      head :not_found
    end
  end
end
