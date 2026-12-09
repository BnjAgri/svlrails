class HomeController < ApplicationController
  QUICK_SHOP_SKUS = %w[SVL-PAIL-P250 SVL-PAIL-S100 SVL-COMP-100 SVL-SPIRATHLON-110].freeze

  def index
    @products = Product.publicly_visible.in_order_of(:sku, QUICK_SHOP_SKUS, filter: false).order(:name, :id).to_a
    @duo_product = @products.find { |product| product.sku == "SVL-PAIL-P250" }
    @spirathlon = @products.find { |product| product.sku == Product::SPIRATHLON_SKU }
  end
end
