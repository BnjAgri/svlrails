class OrderMailer < ApplicationMailer
  helper OrderMailerHelper
  self.delivery_job = OrderMailDeliveryJob
  self.deliver_later_queue_name = :mailers
  SHOP_EMAIL = "spirulineventoux@gmail.com".freeze

  def order_created(order)
    attach_accepted_terms(order)
    customer_message(order, "Commande enregistrée — paiement à confirmer",
      "Votre commande a été enregistrée en attente de paiement. Ce message ne confirme pas un encaissement. Si vous avez déjà réglé, attendez la confirmation de paiement avant toute nouvelle tentative.")
  end

  def order_paid(order)
    verified_payment!(order)
    attach_accepted_terms(order)
    @payment_confirmation = true
    customer_message(order, "Paiement confirmé", "Votre paiement a été confirmé. Merci pour votre commande.")
  end

  def order_sent(order)
    customer_message(order, "Commande expédiée", "Votre commande a été expédiée.")
  end

  def order_done(order)
    customer_message(order, "Commande terminée", "Votre commande est terminée. Merci pour votre confiance.")
  end

  def order_cancelled(order)
    customer_message(order, "Commande annulée", "Votre commande a été annulée. Ce message ne vaut pas confirmation de remboursement. Contactez-nous pour toute question.")
  end

  def new_order(order)
    admin_message(order, "Nouvelle commande — paiement à confirmer",
      "Une commande a été enregistrée en attente de paiement. Ne la préparez pas avant confirmation du paiement et vérification des éventuels incidents.")
  end

  def admin_order_paid(order)
    verified_payment!(order)
    @payment_confirmation = true
    admin_message(order, "Paiement confirmé", "Le paiement de cette commande a été confirmé. Vous pouvez organiser sa préparation après les contrôles habituels.")
  end

  def payment_review_required(incident)
    @incident = incident
    @order = incident.order
    reject_sandbox!(@order)
    recipient = Rails.application.config.x.order_email.admin_email.presence ||
      raise(ArgumentError, "Configurez ADMIN_EMAIL ou les credentials email.admin")
    mail(to: recipient, subject: "Paiement à vérifier — Commande n°#{@order.id}")
  end

  def contact_requested(attributes)
    @contact = ContactRequest.new(attributes)
    raise ArgumentError, "Message invalide." unless @contact.valid?

    mail(to: SHOP_EMAIL, reply_to: @contact.email, subject: "Demande de contact — Spiruline Ventoux Luberon")
  end

  def withdrawal_received(withdrawal)
    @withdrawal = withdrawal
    mail(to: withdrawal.email, subject: "Accusé de réception de votre rétractation", template_name: "withdrawal")
  end

  def withdrawal_requested(withdrawal)
    @withdrawal = withdrawal
    mail(to: SHOP_EMAIL, reply_to: withdrawal.email, subject: "Déclaration de rétractation reçue", template_name: "withdrawal")
  end

  private

  def attach_accepted_terms(order)
    return if order.terms_version.blank?

    attachments["cgv-#{order.terms_version}.txt"] = { mime_type: "text/plain; charset=UTF-8", content: order.terms_text }
  end

  def verified_payment!(order)
    reject_sandbox!(order)
    unless order.paid_at && (order.paid? || order.sent? || order.done?) && !order.payment_review_required?
      raise ArgumentError, "Le paiement de cette commande n’est pas confirmé ou nécessite une vérification."
    end
  end

  def reject_sandbox!(order)
    raise ArgumentError, "Les notifications sandbox sont exclusivement simulées." if order.stripe_sandbox_run
  end

  def customer_message(order, subject, message)
    order_message(order, order.customer_email, subject, message)
  end

  def admin_message(order, subject, message)
    recipient = Rails.application.config.x.order_email.admin_email.presence ||
      raise(ArgumentError, "Configurez ADMIN_EMAIL ou les credentials email.admin")
    order_message(order, recipient, subject, message)
  end

  def order_message(order, recipient, subject, message)
    reject_sandbox!(order)
    @order = order
    @items = order.order_items.includes(:product).order(:id)
    @message = message
    @delivery = order.delivery_snapshot || {}
    @selection = @delivery["selection"] || {}
    @service = @selection["service"] || {}
    mail(to: recipient, subject: "#{subject} — Commande n°#{order.id}", template_name: "notification")
  end
end
