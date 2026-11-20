module ProductsHelper
  PRODUCT_PHOTOS = {
    "SVL-PAIL-P250" => [ "paillettes-pot-250g.jpg", "Un pot de spiruline en paillettes de 250 g — Ventoux Luberon" ],
    "SVL-PAIL-S100" => [ "paillettes-sachet-100g.jpg", "Un sachet de spiruline en paillettes de 100 g — Ventoux Luberon" ],
    "SVL-COMP-100" => [ "comprimes-sachet-100g.jpg", "Un sachet de spiruline en comprimés de 100 g — Ventoux Luberon" ],
    "SVL-SPIRATHLON-110" => [ "spirathlon-sachet-110g.jpg", "Un sachet de Spirathlon à l’acérola de 110 g — Ventoux Luberon" ]
  }.freeze

  def product_photo(product)
    if product.sku != "SVL-PAIL-P250" && product.image_url.present?
      source, alt, size = product.image_url, product.image_alt.presence || product.name, 640
    elsif (photo = PRODUCT_PHOTOS[product.sku])
      source, alt, size = "products/#{photo.first}", photo.last, 1254
    else
      return
    end

    tag.div class: "svl-catalogue-image" do
      image_tag source, alt:, width: size, height: size, loading: "lazy", decoding: "async"
    end
  end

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
