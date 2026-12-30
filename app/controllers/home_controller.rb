class HomeController < ApplicationController
  QUICK_SHOP_SKUS = [ Product::PAILLETTES_LOT_SKU, "SVL-COMP-100", Product::SPIRATHLON_SKU ].freeze

  def index
    @products = Product.publicly_visible.in_order_of(:sku, QUICK_SHOP_SKUS).to_a
    @lot_product = @products.find { |product| product.sku == Product::PAILLETTES_LOT_SKU }
    @starting_price = @products.select { |product| product.purchasable? && product.net_weight_grams == 100 }.map(&:price_cents).min
  end
end
