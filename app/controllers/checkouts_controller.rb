class CheckoutsController < ApplicationController
  FIELDS = {
    email: :customer_email,
    first_name: :shipping_first_name,
    last_name: :shipping_last_name,
    address: :shipping_address,
    postcode: :shipping_postcode,
    city: :shipping_city
  }.freeze

  def new
    if session[:cart].blank?
      redirect_to cart_path, alert: "Your cart is empty."
      return
    end

    @order = Order.new
    if current_user
      FIELDS.each { |source, target| @order.public_send("#{target}=", current_user.public_send(source)) }
    end
  end

  def create
    submitted = params.require(:checkout).permit(*FIELDS.keys)
    attributes = FIELDS.to_h { |source, target| [ target, submitted[source] ] }
    @order = Order.new(attributes.merge(user: current_user))
    CheckoutOrder.new(order: @order, cart: session[:cart]).call
    session[:checkout_order_id] = @order.id
    session.delete(:cart)
    redirect_to order_path(@order), notice: "Order ##{@order.id} created. It is pending; no payment has been taken.", status: :see_other
  rescue CheckoutOrder::InvalidCart => error
    @order.errors.add(:base, error.message)
    render :new, status: :unprocessable_content
  rescue ActiveRecord::RecordInvalid => error
    @order.errors.add(:base, error.message) unless error.record.equal?(@order)
    render :new, status: :unprocessable_content
  end
end
