class OrdersController < ApplicationController
  before_action :load_order

  def show
    response.headers["X-Robots-Tag"] = "noindex"
    @items = @order.order_items.includes(:product).order(:id)
  end

  def cancel_payment
    session[:checkout_order_id] = @order.id
    redirect_to cart_path, notice: "Le paiement ou l’annulation reste à confirmer après votre retour de Stripe. Retrouvez votre commande ci-dessous.", status: :see_other
  end

  private

  def load_order
    @order = Order.find(params[:id])
    owner = current_user && @order.user_id == current_user.id
    guest_owner = @order.user_id.nil? && session[:checkout_order_id].to_s == @order.id.to_s
    raise ActiveRecord::RecordNotFound unless owner || guest_owner
  end
end
