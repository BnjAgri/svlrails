class OrderMailer < ApplicationMailer
  self.delivery_job = OrderMailDeliveryJob
  self.deliver_later_queue_name = :mailers

  def order_created(order)
    customer_message(order, "Order created", "Your order has been created and is awaiting payment.")
  end

  def order_paid(order)
    customer_message(order, "Payment confirmed", "Payment confirmed. Thank you for your order.")
  end

  def order_sent(order)
    customer_message(order, "Order shipped", "Your order has been shipped.")
  end

  def order_done(order)
    customer_message(order, "Order completed", "Your order is completed. Thank you.")
  end

  def order_cancelled(order)
    customer_message(order, "Order cancelled", "Your order has been cancelled.")
  end

  def new_order(order)
    admin_message(order, "New pending order", "A new pending order was created.")
  end

  def admin_order_paid(order)
    admin_message(order, "Payment received", "Payment received for this order.")
  end

  def payment_review_required(incident)
    @incident = incident
    @order = incident.order
    reject_sandbox!(@order)
    recipient = Rails.application.config.x.order_email.admin_email.presence ||
      raise(ArgumentError, "Configure ADMIN_EMAIL or email.admin credentials")
    mail(to: recipient, subject: "Payment requires review — Order ##{@order.id}")
  end

  private

  def reject_sandbox!(order)
    raise ArgumentError, "Les notifications sandbox sont exclusivement simulées." if order.stripe_sandbox_run
  end

  def customer_message(order, subject, message)
    order_message(order, order.customer_email, subject, message)
  end

  def admin_message(order, subject, message)
    recipient = Rails.application.config.x.order_email.admin_email.presence ||
      raise(ArgumentError, "Configure ADMIN_EMAIL or email.admin credentials")
    order_message(order, recipient, subject, message)
  end

  def order_message(order, recipient, subject, message)
    reject_sandbox!(order)
    @order = order
    @items = order.order_items.includes(:product).order(:id)
    @message = message
    mail(to: recipient, subject: "#{subject} — Order ##{order.id}", template_name: "notification")
  end
end
