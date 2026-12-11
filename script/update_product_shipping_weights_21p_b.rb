# Explicit local data maintenance: bin/rails runner script/update_product_shipping_weights_21p_b.rb --apply
# Without --apply, verifies mappings and reports the proposed weight changes only.
raise "Ce correctif est réservé à la base locale development." unless Rails.env.development?

catalogue = YAML.safe_load_file(Rails.root.join("config/product_shipping_weights.yml"), aliases: false)
  .map { |sku, weights| weights.merge("sku" => sku) }
Product.transaction do
  products = Product.where(sku: catalogue.map { |entry| entry.fetch("sku") }).order(:id).lock.to_a
  raise "Les quatre références doivent être présentes exactement une fois." unless products.size == catalogue.size

  protected_before = Product.order(:id).map { |product| product.attributes.except("shipping_weight_grams") }
  products.each do |product|
    entry = catalogue.find { |candidate| candidate.fetch("sku") == product.sku }
    weight = entry.fetch("shipping_weight_grams")
    raise "Poids net ou poids conditionné incohérent : #{product.sku}" unless product.net_weight_grams == entry.fetch("net_weight_grams") &&
      weight.is_a?(Integer) && weight > product.net_weight_grams

    puts "#{product.sku}: #{product.shipping_weight_grams.inspect} -> #{weight} g"
    product.update_columns(shipping_weight_grams: weight) if ARGV == [ "--apply" ]
  end
  protected_after = Product.order(:id).map { |product| product.attributes.except("shipping_weight_grams") }
  raise "Une autre donnée produit a changé." unless protected_before == protected_after
end
puts(ARGV == [ "--apply" ] ? "Poids mis à jour ; autres colonnes produit inchangées." : "Vérification seule ; aucune écriture.")
