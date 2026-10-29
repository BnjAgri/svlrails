class OrderMailer < ApplicationMailer
  helper OrderMailerHelper
  self.delivery_job = OrderMailDeliveryJob
  self.deliver_later_queue_name = :mailers

  # Temporary B6 acceptance check; remove after the separately authorized send.
  def smtp_recipe_b6
    owner = "spirulineventoux@gmail.com"
    unless Rails.env.production? && ENV["RECIPE_ACCESS_ENABLED"] == "true" &&
        ENV["COMMERCIAL_CHECKOUT_ENABLED"] == "false" &&
        ENV["APP_HOST"] == "svl-rails-5d3ac84e41ee.herokuapp.com" &&
        Rails.application.config.x.order_email.from == owner &&
        Rails.application.config.x.order_email.admin_email == owner
      raise ArgumentError, "Recette B6 réservée à la cible privée fermée et au propriétaire."
    end

    mail(to: owner, subject: "Recette Solid Queue SVL Rails — 22E2-B6",
      body: "Message de vérification technique envoyé par Solid Queue. Aucun achat ou paiement n'a été réalisé.",
      content_type: "text/plain; charset=UTF-8")
  end

  def order_created(order)
    customer_message(order, "Commande enregistrée — paiement à confirmer",
      "Votre commande a été enregistrée en attente de paiement. Ce message ne confirme pas un encaissement. Si vous avez déjà réglé, attendez la confirmation de paiement avant toute nouvelle tentative.")
  end

  def order_paid(order)
    verified_payment!(order)
    @payment_confirmation = true
    # Attach owner-approved contractual documents here once their applicable
    # version is established. No legal text/version is currently recorded.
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

  private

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
