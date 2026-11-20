class HomeController < ApplicationController
  def index
    @products = Product.publicly_visible.order(:name).to_a
    @duo_product = @products.find { |product| product.sku == "SVL-PAIL-P250" }
    @show_stockists_link = Stockist.visible.exists?
  end
end
