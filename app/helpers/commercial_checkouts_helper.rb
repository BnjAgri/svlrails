module CommercialCheckoutsHelper
  # Presentation only: preserve service exceptions, internal codes and logs.
  DELIVERY_MESSAGES = {
    stale_selection: "Ce choix a expiré ou votre adresse a changé. Recherchez et choisissez un autre Point Relais.",
    service_unavailable: "Ce Point Relais n’est pas disponible. Recherchez et choisissez un autre relais.",
    invalid_address: "Vérifiez votre adresse : numéro, rue, code postal et commune.",
    invalid_recipient: "Ce service exige un numéro de téléphone. Complétez vos coordonnées.",
    destination_not_allowed: "Cette destination n’est pas encore desservie par notre boutique.",
    home_unverified: "La livraison à domicile est en préparation. Choisissez un Point Relais ou Locker."
  }.freeze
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
    when CalculateCommercialCheckout::Invalid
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
        "La livraison a changé. Recherchez et choisissez un autre Point Relais."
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
