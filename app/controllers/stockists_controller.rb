class StockistsController < ApplicationController
  layout "public"

  def index
    stockists = Stockist.visible.sort_by do |stockist|
      [ I18n.transliterate(stockist.city).downcase, I18n.transliterate(stockist.name).downcase, stockist.id ]
    end
    @stockists_by_city = stockists.group_by { |stockist| I18n.transliterate(stockist.city).downcase }
    @mapbox_token = ENV["MAPBOX_ACCESS_TOKEN"].to_s.strip
    @map_points = stockists.filter_map do |stockist|
      next unless stockist.latitude && stockist.longitude

      { coordinates: [ stockist.longitude.to_f, stockist.latitude.to_f ], name: stockist.name }
    end
  end

  def legacy
    # Visibility can change again if the last confirmed location is hidden.
    response.headers["Cache-Control"] = "no-store"
    if Stockist.visible.exists?
      redirect_to stockists_path, status: :moved_permanently
    else
      head :not_found
    end
  end
end
