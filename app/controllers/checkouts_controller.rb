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
    @attempt = CheckoutAttempt.for_session(session)
    if current_user
      FIELDS.each { |source, target| @order.public_send("#{target}=", current_user.public_send(source)) }
    end
  rescue CheckoutAttempt::Invalid
    redirect_to cart_path, alert: "This checkout session has changed. Clear the cart and start again."
  end

  def create
    submitted = params.require(:checkout).permit(*FIELDS.keys, :attempt_token)
    attributes = FIELDS.to_h { |source, target| [ target, submitted[source] ] }
    @order = Order.new(attributes.merge(user: current_user))
    @attempt = CheckoutAttempt.for_session(session, submitted_token: submitted[:attempt_token])
    checkout = CheckoutOrder.new(order: @order, cart: session[:cart], attempt: @attempt,
      session_digest: CheckoutAttempt.session_digest(session))
    @order = checkout.call
    session[:checkout_order_id] = @order.id
    session.delete(:cart) if session[:checkout_cart_token] == @attempt.token
    notice = checkout.created? ? "Order ##{@order.id} created. It is pending; no payment has been taken." :
      "Order ##{@order.id} already exists. Showing the saved order."
    redirect_to order_path(@order), notice: notice, status: :see_other
  rescue CheckoutAttempt::Invalid
    head :not_found
  rescue CheckoutOrder::InvalidCart => error
    @order.errors.add(:base, error.message)
    render :new, status: :unprocessable_content
  rescue ActiveRecord::RecordInvalid => error
    @order.errors.add(:base, error.message) unless error.record.equal?(@order)
    render :new, status: :unprocessable_content
  end
end
