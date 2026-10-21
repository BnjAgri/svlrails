module Admin::OrdersHelper
  def order_packaging(items)
    Delivery::PackagingSelector.load.for_order_items(items)
  end

  def order_delivery_details(order)
    snapshot = order.delivery_snapshot.is_a?(Hash) ? order.delivery_snapshot : {}
    selection = snapshot["selection"].is_a?(Hash) ? snapshot["selection"] : {}
    service = selection["service"].is_a?(Hash) ? selection["service"] : {}
    recipient = selection["recipient"].is_a?(Hash) ? selection["recipient"] : {}
    mode = case selection["mode"]
    when "relay" then service["kind"] == "locker" ? "Locker" : "Point Relais"
    when "home" then "Domicile"
    else "Non enregistré"
    end
    { mode: mode, service: service, phone: recipient["phone"], simulated: selection["test_data"] == true }
  end

  def parcel_address(address)
    parts = [ address["street"] || address["address_line_1"],
      [ address["postcode"] || address["postal_code"], address["city"] ].select { |value| value.is_a?(String) && value.present? }.join(" "),
      address["country_code"] ].select { |value| value.is_a?(String) && value.present? }
    parts.any? ? parts.join(", ") : "Non renseignée"
  end

  def order_shipping_configuration
    # Read configuration only; never build a network client from the admin view.
    Rails.env.test? ? Delivery::SendcloudConfiguration.new : Delivery::SendcloudConfiguration.load
  end

  def packaging_manual_message(packaging)
    case packaging.fetch("code")
    when "invalid_product_weight"
      "Vérification manuelle nécessaire : poids produit absent, incohérent ou référence historique différente du catalogue actuel."
    when "empty_cart", "unknown_product", "invalid_lines"
      "Vérification manuelle nécessaire : composition de commande absente ou produit non reconnu."
    else
      "Capacité à vérifier : cette composition n’a pas été essayée dans l’emballage conseillé. Le poids peut être préparé sans validation individuelle du panier."
    end
  end
end
