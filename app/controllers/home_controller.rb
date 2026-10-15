class HomeController < ApplicationController
  def index
    @products = Product.publicly_visible.order(:name)
  end
end
