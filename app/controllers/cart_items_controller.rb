class CartItemsController < ApplicationController
  before_action :load_cart

  rescue_from ArgumentError, with: :invalid_quantity
  rescue_from ActiveRecord::RecordNotFound, with: :unavailable_product

  def create
    @cart.add(params[:product_id], params.fetch(:quantity, 1))
    if UmamiJob.website(request.host)
      flash[:added_product] = @cart.items.find { |item| item.product_id == params[:product_id].to_s }&.product&.sku || "product"
    end
    redirect_to cart_path, notice: "Produit ajouté au panier.", status: :see_other
  end

  def update
    @cart.update(params[:product_id], params[:quantity])
    redirect_to cart_path, notice: "Panier mis à jour.", status: :see_other
  end

  def destroy
    @cart.remove(params[:product_id])
    redirect_to cart_path, notice: "Produit supprimé du panier.", status: :see_other
  end

  private

  def load_cart
    @cart = SessionCart.new(session)
  end

  def invalid_quantity(error)
    redirect_to cart_path, alert: error.message, status: :see_other
  end

  def unavailable_product
    redirect_to cart_path, alert: "Ce produit est indisponible. Vous pouvez le supprimer du panier.", status: :see_other
  end
end
