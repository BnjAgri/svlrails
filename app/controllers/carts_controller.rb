class CartsController < ApplicationController
  def show
    @cart = SessionCart.new(session)
  end

  def destroy
    SessionCart.new(session).clear
    redirect_to cart_path, notice: "Cart cleared.", status: :see_other
  end
end
