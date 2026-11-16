module CommercialCheckoutsHelper
  def checkout_payment_label
    # Card is the qualified B9 launch method; read overrides without changing Stripe.
    methods = ENV.fetch("STRIPE_PAYMENT_METHOD_TYPES", "card").split(",")
    names = methods.filter_map { |method| { "card" => "carte", "sepa_debit" => "prélèvement SEPA" }[method] }
    "Paiement par #{names.join(' ou ')}" if names.any?
  end

  # Presentation only: preserve service exceptions, internal codes and logs.
  DELIVERY_MESSAGES = {
    stale_selection: "Ce choix a expiré ou votre adresse a changé. Vérifiez et confirmez à nouveau votre livraison.",
    service_unavailable: "Cette livraison n’est pas disponible. Vérifiez l’adresse ou choisissez une autre livraison.",
    invalid_address: "Vérifiez votre adresse : numéro, rue, code postal et commune.",
    invalid_recipient: "Ce service exige un numéro de téléphone. Complétez vos coordonnées.",
    destination_not_allowed: "Cette destination n’est pas encore desservie par notre boutique.",
    home_unverified: "La livraison à domicile est en préparation. Choisissez un Point Relais ou Locker."
  }.freeze

  def checkout_order_heading(order, generation)
    return "Vérification du paiement nécessaire" if order.payment_review_required?
    return "Paiement confirmé" if order.paid_at && (order.paid? || order.sent? || order.done?)
    return "Commande annulée" if order.cancelled?
    return "Paiement en cours de confirmation" if generation&.review?
    return "Préparation du paiement en attente" if generation.nil? || generation.creating?
    "Commande enregistrée"
  end

  def checkout_order_message(order, generation)
    return "Nous vérifions la situation financière de votre commande. N’effectuez pas un nouveau paiement." if order.payment_review_required? || generation&.review? && order.pending?
    return "Votre paiement a été confirmé par notre service de paiement." if order.paid_at && (order.paid? || order.sent? || order.done?)
    return "Votre commande a été annulée après vérification financière." if order.cancelled?
    return "La préparation est en attente ou son résultat est incertain. Votre commande est conservée ; reprenez son suivi sans créer une autre commande." if generation.nil? || generation.creating?
    "Votre commande est conservée. Le paiement reste à confirmer par notre service de paiement. Le retour du navigateur ne vaut pas confirmation."
  end
  PROMOTION_MESSAGES = {
    inactive_code: "Ce code promotionnel n’est plus disponible. Choisissez un autre code ou retirez-le.",
    expired: "Ce code promotionnel a expiré. Choisissez un autre code ou retirez-le.",
    not_started: "Ce code promotionnel n’est pas encore valable.",
    quota_reached: "Ce code promotionnel n’est plus disponible. Choisissez un autre code ou retirez-le.",
    already_used: "Ce code a déjà été utilisé pour cette adresse e-mail.",
    insufficient_subtotal: "Le montant des produits est insuffisant pour ce code.",
    customer_required: "Vérifiez votre adresse e-mail pour appliquer ce code.",
    invalid_promotion: "Ce code ne peut pas être appliqué. Choisissez un autre code ou retirez-le."
  }.freeze

  def checkout_error_message(error)
    case error
    when Delivery::Preparation::Error
      DELIVERY_MESSAGES.fetch(error.code, "La livraison ne peut pas être confirmée. Relancez la recherche ou réessayez plus tard.")
    when CalculateCommercialCheckout::Invalid, PromotionReservations::Invalid
      PROMOTION_MESSAGES.fetch(error.code) do
        DELIVERY_MESSAGES.fetch(error.code, "Votre récapitulatif n’est pas disponible. Actualisez-le ou réessayez plus tard.")
      end
    else
      case error.message
      when "Code promotionnel inconnu."
        "Code promotionnel inconnu. Vérifiez sa saisie ou retirez-le."
      when "Cette tentative possède déjà une commande."
        "Cette commande a déjà été enregistrée. Retrouvez-la depuis votre panier."
      when "Un produit est indisponible. Modifiez votre panier.", "Panier vide ou invalide."
        "Vérifiez votre panier et retirez les produits indisponibles."
      when "Les preuves de livraison ont expiré ou le colis a changé.", "Le service ne correspond pas au profil colis validé."
        "La livraison a changé. Vérifiez et choisissez à nouveau votre livraison."
      when "Ce devis a expiré ou a changé. Actualisez le devis avant de le confirmer.",
          "Le devis a expiré. Confirmez un nouveau devis.", "Le devis a changé. Confirmez un nouveau devis.",
          "Le devis accepté ne correspond pas à cette tentative."
        "Votre devis a expiré ou a changé. Actualisez-le et vérifiez les nouveaux montants avant de confirmer."
      else
        "Votre récapitulatif n’est pas disponible pour le moment. Veuillez réessayer plus tard."
      end
    end
  end
end
