# The delivery commitment is owner-approved; opening sales remains separate.
class SalesTerms
  VERSION = "b10-e2-2026-11-16-v2-draft".freeze
  DELIVERY_COMMITMENT = "Livraison sous 7 jours ouvrés à compter de la confirmation du paiement".freeze
  DELIVERY_NOTE = "Préparation et transport compris, en France métropolitaine, Corse comprise.".freeze

  def self.text
    "Conditions générales de vente — version #{VERSION}\n\n#{File.read(Rails.root.join('config/sales_terms', "#{VERSION}.txt"))}"
  end

  def self.order_attributes(version)
    raise CommercialCheckout::Invalid, "Vérifiez et acceptez la version actuelle des CGV." unless version == VERSION

    { terms_version: VERSION, terms_accepted_at: Time.current, terms_text: text,
      delivery_commitment: "#{DELIVERY_COMMITMENT}. #{DELIVERY_NOTE}" }
  end
end
