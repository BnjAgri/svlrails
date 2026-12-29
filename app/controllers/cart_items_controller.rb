class CartItemsController < ApplicationController
  before_action :load_cart

  rescue_from ArgumentError, with: :invalid_quantity
  rescue_from ActiveRecord::RecordNotFound, with: :unavailable_product

  def create
    quantity = params.fetch(:quantity, 1)
    @cart.add(params[:product_id], quantity)
    if UmamiJob.website(request.host)
      product = @cart.items.find { |item| item.product_id == params[:product_id].to_s }&.product
      if product
        quantity = Integer(quantity.to_s, 10)
        amount = product.price_cents * quantity - product.quantity_discount_cents(quantity)
        source = params[:source].presence_in(%w[home shop product cart])
        offer = params[:offer].presence_in(%w[duo lot_4 lot_10])
        flash[:umami_add] = { product: product.sku, quantity: quantity, amount_eur: amount.fdiv(100),
          source: source, offer: offer }.compact
      end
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
