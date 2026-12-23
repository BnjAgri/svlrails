class ProductsController < ApplicationController
  def index
    @delivery_rules = CommercialPolicy.load.configuration.fetch("delivery")
    @products = Product.publicly_visible.order(:name, :id).to_a
    @duo_product = @products.find { |product| product.sku == "SVL-PAIL-P250" }
    @lot_product = @products.find { |product| product.sku == Product::PAILLETTES_LOT_SKU }
    @products = [ @lot_product ] + (@products - [ @lot_product ]) if @lot_product
  end

  def show
    @product = Product.publicly_visible.find_by!(slug: params[:slug])
  end
end
