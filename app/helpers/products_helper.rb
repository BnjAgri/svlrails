module ProductsHelper
  PRODUCT_PHOTOS = {
    "SVL-PAIL-P250" => [ "paillettes-pot-250g.jpg", "Un pot de spiruline en paillettes de 250 g — Ventoux Luberon" ],
    "SVL-PAIL-S100" => [ "paillettes-sachet-100g.jpg", "Un sachet de spiruline en paillettes de 100 g — Ventoux Luberon" ],
    "SVL-COMP-100" => [ "comprimes-sachet-100g.jpg", "Un sachet de spiruline en comprimés de 100 g — Ventoux Luberon" ],
    "SVL-SPIRATHLON-110" => [ "spirathlon-sachet-110g.jpg", "Un sachet de Spirathlon à l’acérola de 110 g — Ventoux Luberon" ]
  }.freeze

  def product_photo(product)
    source, alt, size = product_photo_attributes(product)
    return unless source

    tag.div class: "svl-catalogue-image" do
      image_tag source, alt:, width: size, height: size, loading: "lazy", decoding: "async"
    end
  end

  def product_photo_url(product)
    source, = product_photo_attributes(product)
    canonical_image_url(source) if source
  end

  def shop_price(cents, strip_insignificant_zeros: false, format: "%n %u")
    number_to_currency(cents.to_d / 100, unit: "€", format:, separator: ",", delimiter: " ", strip_insignificant_zeros:)
  end

  def shop_display_price(cents)
    shop_price(cents, strip_insignificant_zeros: (cents % 100).zero?, format: "%n %u")
  end

  def shop_weight(grams)
    if grams >= 1000 && (grams % 1000).zero?
      "#{grams / 1000} kg"
    else
      "#{grams} g"
    end
  end

  def shop_price_per_100g(cents, grams)
    return unless grams&.positive?

    price = cents.to_d * 100 / grams
    "#{shop_display_price(price)} / 100 g"
  end

  def shop_saving_per_gram(product, reference)
    return unless product.net_weight_grams&.positive? && reference&.net_weight_grams&.positive? && reference.price_cents.positive?

    reference_price = reference.price_cents.to_d / reference.net_weight_grams
    product_price = product.price_cents.to_d / product.net_weight_grams
    saving = ((1 - product_price / reference_price) * 100).round
    saving if saving.positive?
  end

  def product_meta_description(product)
    description = product.short_description.presence || product.description.presence ||
      "#{product.name}. Retrouvez cette référence de Spiruline Ventoux Luberon et ses informations de conditionnement."
    truncate(description.squish, length: 155)
  end

  def shop_canonical_url(product = nil)
    path = product ? shop_product_path(slug: product.slug) : shop_path
    canonical_site_url(path)
  end

  private

  def product_photo_attributes(product)
    if product.sku != "SVL-PAIL-P250" && product.image_url.present?
      [ product.image_url, product.image_alt.presence || product.name, 640 ]
    elsif (photo = PRODUCT_PHOTOS[product.sku])
      [ "products/#{photo.first}", photo.last, 1254 ]
    end
  end
end
