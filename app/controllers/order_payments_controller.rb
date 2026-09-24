class OrderPaymentsController < OrdersController
  def create
    checkout = CreateStripeCheckoutSession.new(
      order: @order, success_url: order_url(@order), cancel_url: cancel_payment_order_url(@order)
    ).call
    redirect_to checkout.url, allow_other_host: true, status: :see_other
  rescue CreateStripeCheckoutSession::Unavailable => error
    redirect_to order_path(@order), alert: error.message, status: :see_other
  rescue Stripe::StripeError
    redirect_to order_path(@order), alert: "Stripe is unavailable. Your order is saved; please try again.", status: :see_other
  end
end
