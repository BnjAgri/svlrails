module ProductsHelper
  def shop_price(cents)
    number_to_currency(cents.to_d / 100, unit: "€", format: "%n %u", separator: ",", delimiter: " ")
  end

  def product_meta_description(product)
    description = product.short_description.presence || product.description.presence ||
      "#{product.name}. Retrouvez cette référence de Spiruline Ventoux Luberon et ses informations de conditionnement."
    truncate(description.squish, length: 155)
  end

  def shop_canonical_url(product = nil)
    path = product ? shop_product_path(slug: product.slug) : shop_path
    "https://www.spiruline-ventoux-luberon.fr#{path}"
  end
end
