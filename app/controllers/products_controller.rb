class ProductsController < ApplicationController
  def index
    @products = Product.publicly_visible.order(:name, :id).to_a
    @duo_product = @products.find { |product| product.sku == "SVL-PAIL-P250" }
  end

  def show
    @product = Product.publicly_visible.find_by!(slug: params[:slug])
  end
end
