module StructuredDataHelper
  SCHEMA = "https://schema.org".freeze
  ORGANIZATION_NAME = "Spiruline Ventoux Luberon".freeze

  def json_ld(data)
    tag.script(json_escape(data.to_json).html_safe, type: "application/ld+json")
  end

  def organization_structured_data
    home_url = canonical_site_url(root_path)
    {
      "@context" => SCHEMA,
      "@type" => "Organization",
      "@id" => "#{home_url}#organization",
      name: ORGANIZATION_NAME,
      url: home_url,
      logo: canonical_image_url("legacy/logo_home.png"),
      email: "spirulineventoux@gmail.com",
      address: {
        "@type" => "PostalAddress",
        streetAddress: "1784 chemin des Brunettes",
        postalCode: "84210",
        addressLocality: "Pernes-les-Fontaines",
        addressCountry: "FR"
      }
    }
  end

  def product_structured_data(product)
    url = shop_canonical_url(product)
    data = {
      "@context" => SCHEMA,
      "@type" => "Product",
      name: product.name,
      sku: product.sku.presence,
      url:,
      image: product_photo_url(product),
      description: product.description.presence || product.short_description.presence
    }.compact

    if CommercialCheckoutAccess.open?
      data[:offers] = {
        "@type" => "Offer",
        url:,
        price: format("%d.%02d", *product.price_cents.divmod(100)),
        priceCurrency: "EUR",
        availability: "#{SCHEMA}/#{product.purchasable? ? 'InStock' : 'OutOfStock'}"
      }
    end
    data
  end

  def product_breadcrumb_structured_data(product)
    {
      "@context" => SCHEMA,
      "@type" => "BreadcrumbList",
      itemListElement: [
        { "@type" => "ListItem", position: 1, name: "Boutique", item: shop_canonical_url },
        { "@type" => "ListItem", position: 2, name: product.name, item: shop_canonical_url(product) }
      ]
    }
  end

  def article_structured_data(article)
    data = {
      "@context" => SCHEMA,
      "@type" => "BlogPosting",
      headline: article.title,
      url: canonical_site_url(public_article_path(article)),
      datePublished: article.published_at.iso8601,
      description: article_meta_description(article)
    }
    data[:image] = canonical_image_url(article.image_url) if article.image_url.present?
    if (name = article_author(article))
      data[:author] = { "@type" => article.legacy_path.present? ? "Organization" : "Person", name: }
    end
    data
  end
end
