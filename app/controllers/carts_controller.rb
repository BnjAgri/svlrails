class CartsController < ApplicationController
  def show
    response.headers["Cache-Control"] = "private, no-store"
    response.headers["X-Robots-Tag"] = "noindex"
    @cart = SessionCart.new(session)
    @delivery_policy = CommercialPolicy.load
  end

  def destroy
    SessionCart.new(session).clear
    redirect_to cart_path, notice: "Panier vidé.", status: :see_other
  end
end
