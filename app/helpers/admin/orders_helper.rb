module Admin::OrdersHelper
  def order_packaging(items)
    lines = items.map do |item|
      product = item.product
      sku = item.product_sku.presence || product&.sku
      # A historical SKU cannot borrow weights from a renamed/replaced reference.
      same_reference = product && sku == product.sku
      { "sku" => sku, "quantity" => item.quantity,
        "net_weight_grams" => same_reference ? product.net_weight_grams : nil,
        "shipping_weight_grams" => same_reference ? product.shipping_weight_grams : nil }
    end
    Delivery::PackagingSelector.load.call(lines: lines)
  end

  def packaging_manual_message(packaging)
    case packaging.fetch("code")
    when "invalid_product_weight"
      "Vérification manuelle nécessaire : poids produit absent, incohérent ou référence historique différente du catalogue actuel."
    when "empty_cart", "unknown_product", "invalid_lines"
      "Vérification manuelle nécessaire : composition de commande absente ou produit non reconnu."
    else
      "Vérification manuelle nécessaire : cette composition n’est pas validée pour la capacité de l’emballage conseillé."
    end
  end
end
