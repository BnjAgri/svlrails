module OrderMailerHelper
  def order_mail_amount(cents, currency = "EUR")
    amount = format("%d,%02d", *cents.divmod(100))
    "#{amount} #{currency.to_s.upcase == 'EUR' ? '€' : currency.to_s.upcase}"
  end

  def order_mail_status(order)
    { "pending" => "En attente de paiement", "paid" => "Payée", "sent" => "Expédiée",
      "done" => "Terminée", "cancelled" => "Annulée" }.fetch(order.status)
  end

  def order_mail_incident_reason(reason)
    { "amount_or_currency_mismatch" => "Le montant ou la devise ne correspond pas à la commande.",
      "late_payment" => "Un paiement a été reçu après l’annulation de la commande.",
      "distinct_payment" => "Un autre paiement a été constaté pour cette commande.",
      "previous_generation_payment" => "Le paiement concerne une tentative de paiement antérieure.",
      "payment_requires_review" => "Un incident de paiement doit être résolu." }
      .fetch(reason, "La situation du paiement nécessite un rapprochement dans Stripe.")
  end
end
