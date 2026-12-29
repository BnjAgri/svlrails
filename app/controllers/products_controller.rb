class ProductsController < ApplicationController
  def index
    @delivery_rules = CommercialPolicy.load.configuration.fetch("delivery")
    @products = Product.publicly_visible.in_order_of(:sku,
      [ Product::PAILLETTES_LOT_SKU, "SVL-COMP-100", Product::SPIRATHLON_SKU ], filter: false).order(:name, :id).to_a
    @pot_product = @products.find { |product| product.sku == "SVL-PAIL-P250" }
    @lot_product = @products.find { |product| product.sku == Product::PAILLETTES_LOT_SKU }
    @discovery_products = @products - [ @pot_product ]
  end

  def show
    @product = Product.publicly_visible.find_by!(slug: params[:slug])
  end
end
