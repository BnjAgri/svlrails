class CartsController < ApplicationController
  def show
    response.headers["X-Robots-Tag"] = "noindex"
    @cart = SessionCart.new(session)
  end

  def destroy
    SessionCart.new(session).clear
    redirect_to cart_path, notice: "Panier vidé.", status: :see_other
  end
end
