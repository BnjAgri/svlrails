class OrderMailer < ApplicationMailer
  include BuyerMailBranding
  helper OrderMailerHelper
  self.delivery_job = OrderMailDeliveryJob
  self.deliver_later_queue_name = :mailers
  SHOP_EMAIL = "spirulineventoux@gmail.com".freeze

  # Kept for mail jobs already serialized by previous releases.
  def order_created(order)
    attach_accepted_terms(order)
    customer_message(order, "Commande enregistrée — paiement à confirmer",
      "Votre commande a été enregistrée en attente de paiement. Ce message ne confirme pas un encaissement. Si vous avez déjà réglé, attendez la confirmation de paiement avant toute nouvelle tentative.")
  end

  def order_paid(order)
    verified_payment!(order)
    attach_accepted_terms(order)
    @payment_confirmation = true
    host = default_url_options[:host].presence || ApplicationController.helpers.canonical_site_url("")
    @withdrawal_url = withdrawal_url(host: host)
    if order.user_id.nil?
      @claim_order_url = claim_order_url(host: host, claim_token: order.signed_id(purpose: :guest_order_claim, expires_in: 90.days))
    end
    customer_message(order, "Votre commande est confirmée", "Votre paiement a été confirmé. Merci pour votre commande !", html: true)
  end

  def order_sent(order)
    customer_message(order, "Commande expédiée", "Votre commande a été expédiée.")
  end

  def commercial_order_sent(order, carrier, mode, tracking_number, tracking_url)
    reject_sandbox!(order)
    @order, @carrier, @mode, @tracking_number, @tracking_url = order, carrier, mode, tracking_number, tracking_url
    buyer_message(to: order.customer_email, subject: "Votre spiruline est en route !", template_name: "commercial_order_sent")
  end

  def order_done(order)
    customer_message(order, "Commande terminée", "Votre commande est terminée. Merci pour votre confiance.", html: true)
  end

  def order_cancelled(order)
    customer_message(order, "Commande annulée", "Votre commande a été annulée. Ce message ne vaut pas confirmation de remboursement. Contactez-nous pour toute question.", html: true)
  end

  # Kept for mail jobs already serialized by previous releases.
  def new_order(order)
    admin_message(order, "Nouvelle commande — paiement à confirmer",
      "Une commande a été enregistrée en attente de paiement. Ne la préparez pas avant confirmation du paiement et vérification des éventuels incidents.")
  end

  def admin_order_paid(order)
    verified_payment!(order)
    @admin_order_url = admin_order_url(order) if default_url_options[:host].present?
    admin_message(order, "Nouvelle commande payée à préparer", "Le paiement de cette commande a été confirmé. Vous pouvez préparer le colis.",
      template_name: "admin_order_paid")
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
    buyer_message(to: withdrawal.email, subject: "Accusé de réception de votre rétractation", template_name: "withdrawal")
  end

  def withdrawal_requested(withdrawal)
    @withdrawal = withdrawal
    mail(to: SHOP_EMAIL, reply_to: withdrawal.email, subject: "Déclaration de rétractation reçue") do |format|
      format.text { render "withdrawal" }
    end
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

  def customer_message(order, subject, message, html: false)
    order_message(order, order.customer_email, subject, message, html: html)
  end

  def admin_message(order, subject, message, template_name: "notification")
    recipient = Rails.application.config.x.order_email.admin_email.presence ||
      raise(ArgumentError, "Configurez ADMIN_EMAIL ou les credentials email.admin")
    order_message(order, recipient, subject, message, template_name: template_name)
  end

  def order_message(order, recipient, title, message, template_name: "notification", html: false)
    reject_sandbox!(order)
    @order = order
    @items = order.order_items.includes(:product).order(:id)
    @message = message
    @delivery = order.delivery_snapshot || {}
    @selection = @delivery["selection"] || {}
    @service = @selection["service"] || {}
    subject = "#{title} — Commande n°#{order.id}"
    if html
      buyer_message(to: recipient, subject: subject, title: title, template_name: template_name)
    else
      mail(to: recipient, subject: subject) { |format| format.text { render template_name } }
    end
  end

  def buyer_message(to:, subject:, template_name:, title: subject)
    @title = title
    attach_buyer_logo
    mail(to: to, subject: subject) do |format|
      format.text { render template_name }
      format.html { render template_name, layout: "buyer_mailer" }
    end
  end
end
