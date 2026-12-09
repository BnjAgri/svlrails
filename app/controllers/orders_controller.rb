class OrdersController < ApplicationController
  before_action :private_customer_response
  before_action :authenticate_user!, only: [ :index, :renew ]
  before_action :load_order, only: [ :show, :cancel_payment, :renew ]

  def index
    @orders = current_user.orders.commercial_sales.order(created_at: :desc, id: :desc) if current_user.confirmed?
  end

  def show
    @items = @order.order_items.includes(:product).order(:id)
    @renewable_order = renewable_order?
  end

  def renew
    raise ActiveRecord::RecordNotFound unless renewable_order?

    cart = SessionCart.new(session)
    added = []
    skipped = []
    @order.order_items.includes(:product).order(:id).each do |item|
      name = item.display_product_name
      quantity = cart.add(item.product_id, item.quantity, up_to_limit: true)
      if quantity.positive?
        price_change = " (prix actuel #{helpers.shop_price(item.product.price_cents)})" if item.product.price_cents != item.unit_price_cents
        added << "#{name} × #{quantity}#{price_change}"
      end
      skipped << "#{name} × #{item.quantity - quantity} (limite du panier atteinte)" if quantity < item.quantity
    rescue ActiveRecord::RecordNotFound
      skipped << "#{name} × #{item.quantity} (indisponible)"
    end

    flash[:notice] = "Ajout au panier — #{added.join(' · ').truncate(750)}." if added.any?
    if skipped.any?
      summary = added.empty? ? "Aucun article ajouté. " : ""
      flash[:alert] = "#{summary}Quantités non reprises — #{skipped.join(' · ').truncate(750)}."
    elsif added.empty?
      flash[:alert] = "Cette commande ne contient aucun article à reprendre."
    end
    redirect_to cart_path, status: :see_other
  end

  def claim
    @claim_token = params[:claim_token]
    @claim_order = guest_order_for_claim
    if @claim_order && !user_signed_in?
      store_location_for(:user, claim_order_path(claim_token: @claim_token))
    end
  end

  def attach
    @claim_order = guest_order_for_claim
    unless @claim_order && current_user
      return redirect_to claim_order_path(claim_token: params[:claim_token]), status: :see_other
    end

    attached = current_user.with_lock do
      @claim_order.with_lock do
        if current_user.verified_checkout_email?(@claim_order.customer_email) &&
            (@claim_order.user_id.nil? || @claim_order.user_id == current_user.id) && @claim_order.claimable_payment?
          @claim_order.update!(user: current_user)
        end
      end
    end

    if attached
      redirect_to order_path(@claim_order), notice: "La commande a été ajoutée à votre historique.", status: :see_other
    else
      redirect_to claim_order_path(claim_token: params[:claim_token]), status: :see_other
    end
  end

  def cancel_payment
    session[:checkout_order_id] = @order.id
    redirect_to cart_path, notice: "Le paiement ou l’annulation reste à confirmer après votre retour de Stripe. Retrouvez votre commande ci-dessous.", status: :see_other
  end

  private

  def renewable_order?
    current_user&.confirmed? && @order.user_id == current_user.id && @order.claimable_payment?
  end

  def guest_order_for_claim
    token = params[:claim_token]
    return unless token.is_a?(String) && token.bytesize <= 512

    order = Order.find_signed(token, purpose: :guest_order_claim)
    return unless order&.claimable_payment?
    return if order.user_id && order.user_id != current_user&.id

    order
  end

  def load_order
    @order = Order.commercial_sales.find(params[:id])
    owner = current_user&.confirmed? && @order.user_id == current_user.id
    guest_owner = @order.user_id.nil? && session[:checkout_order_id].to_s == @order.id.to_s
    raise ActiveRecord::RecordNotFound unless owner || guest_owner
  end
end
