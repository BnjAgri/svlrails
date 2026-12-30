require "test_helper"
require "minitest/mock"

class ProductsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @products = YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml")).map do |attributes|
      Product.create!(attributes.merge("active" => true))
    end
    @product = @products.first
    @comprimes = @products.find { |product| product.sku == "SVL-COMP-100" }
    @pot = @products.find { |product| product.sku == "SVL-PAIL-P250" }
    @spirathlon = @products.find { |product| product.sku == "SVL-SPIRATHLON-110" }
  end

  test "shop uses the public layout navigation active database products and SEO" do
    @product.update!(active: false)
    get shop_path
    assert_response :success
    assert_equal "/boutique/", shop_path
    assert_select "body.svl-public"
    assert_select "h1", "La boutique de la ferme"
    assert_select "nav a[href=?][aria-current=page]", shop_path, text: "Boutique"
    assert_select "link[rel=canonical][href=?]", "https://www.spiruline-ventoux-luberon.fr/boutique/"
    assert_select "meta[name=description][content]"
    assert_select ".svl-catalogue-card", count: 3
    assert_select "#shop-product-#{@product.id}", count: 0
    assert_select "#shop-product-#{@pot.id}" do
      assert_select ".svl-catalogue-format", text: /250[[:space:]]g/
      assert_select ".svl-catalogue-price", text: /39,50[[:space:]]€ TTC/
      assert_select "a[href=?]", shop_product_path(slug: @pot.slug), minimum: 1
    end
  end

  test "the shop leads with the three entry products and keeps the grouped offers below them" do
    get shop_path
    assert_response :success
    assert_equal [ "Choisissez votre spiruline", "Faites des économies sur votre cure", "Faites le plein de spiruline", "Commandez directement auprès du producteur" ],
      css_select(".svl-shop-section > h2").map(&:text)
    assert_equal [ "Spiruline en paillettes", "Spiruline en comprimés", "Spirathlon®" ], css_select("#produits-unite h3").map(&:text)
    assert_select "#produits-unite a[href='#pot-250-g']", text: /Voir le pot de 250[[:space:]]g/
    assert_select "#formats-paillettes #format-quatre-sachets + #pot-250-g .svl-sachet-format__unit-price", text: /15,80[[:space:]]€ \/[[:space:]]100[[:space:]]g/
    assert_select ".svl-shop-delivery a[href=?]", questions_path(anchor: "mondial-relay"), text: "Modalités de livraison"
    assert_select ".svl-shop-delivery", text: /À domicile 5,90[[:space:]]€.*Point[[:space:]]Relais ou Locker 3,50[[:space:]]€.*60[[:space:]]€ d’achats/m
    assert_select ".svl-shop-origin", text: "Cultivée en Provence, vendue directement par son producteur."
    assert_select "#bulk-heading + p", text: "Issue de ma dernière saison de production, ma spiruline se conserve jusqu’à 2 ans après sa récolte."
    assert_select "#produits-unite .svl-shop-duration", text: /≈[[:space:]]1[[:space:]]mois de cure/, count: 3
    assert_select "#pot-250-g .svl-shop-duration", text: /≈[[:space:]]2,5[[:space:]]à[[:space:]]3[[:space:]]mois de cure/
    assert_select "#shop-product-#{@spirathlon.id} strong", text: /90[[:space:]]mg de vitamine[[:space:]]C pour 5[[:space:]]g/
  end

  test "shop savings follow catalogue prices and relay offers follow the delivery threshold" do
    get shop_path
    assert_select "#pot-250-g .svl-shop-saving", text: "Près de 10 % d'économie"
    assert_select "#pot-250-g .svl-shop-offer-note", text: "Par rapport au sachet de 100 g."
    assert_select "#lot-dix-sachets .svl-shop-offer-note", text: "175 € achetés séparément"
    assert_select "#lot-dix-sachets .svl-shop-saving", text: "25 € d'économie"
    assert_select "#lot-dix-sachets .svl-sachet-format__unit-price", text: "15 € / 100 g"
    assert_select "#duo-de-la-ferme .svl-sachet-format__unit-price", text: "15,80 € / 100 g"
    assert_select "#duo-de-la-ferme .svl-duo__delivery, #lot-dix-sachets .svl-duo__delivery", text: "Livraison offerte en Point Relais ou Locker", count: 2
    assert_select "#duo-de-la-ferme .svl-shop-saving", count: 0

    @product.update!(price_cents: 1600)
    @pot.update!(price_cents: 2900)
    get shop_path
    assert_select "#format-quatre-sachets .svl-shop-saving", count: 0
    assert_select "#pot-250-g .svl-shop-saving", text: /Près de 28[[:space:]]%/
    assert_select "#lot-dix-sachets .svl-shop-offer-note", text: "160 € achetés séparément"
    assert_select "#lot-dix-sachets .svl-shop-saving", text: "10 € d'économie"
    assert_select "#duo-de-la-ferme .svl-duo__delivery", count: 0

    configuration = CommercialPolicy.load.configuration.deep_dup
    configuration.fetch("delivery").fetch("relay")["free_from_products_after_discount_cents"] = nil
    CommercialPolicy.stub(:load, CommercialPolicy.new(configuration)) do
      get shop_path
      assert_response :success
      assert_select ".svl-shop-delivery__threshold, #duo-de-la-ferme .svl-duo__delivery, #lot-dix-sachets .svl-duo__delivery", count: 0
    end
  end

  test "entirely inactive catalogue renders an honest empty state without publishing products" do
    Product.update_all(active: false)
    originals = Product.order(:id).map(&:attributes)
    get shop_path
    assert_response :success
    assert_select ".svl-catalogue-empty", text: /Vente directe au marché/
    assert_select ".svl-catalogue-card, #duo-de-la-ferme", count: 0
    assert_select "form[action=?]", cart_items_path, count: 0
    assert_equal originals, Product.order(:id).map(&:attributes)
  end

  test "product slug page displays stored commercial fields and escaped descriptions" do
    @product.update!(short_description: "Un format pratique.", description: "Texte complet.\n\n<script>alert(1)</script>",
      ingredients: "Composition renseignée", storage_instructions: "Conservation renseignée",
      image_url: "https://res.cloudinary.com/example/image/upload/sachet.jpg", image_alt: "Photographie du sachet")
    get shop_product_path(slug: @product.slug)
    assert_response :success
    assert_select "h1", @product.name
    assert_select "title", "#{@product.name} | Spiruline Ventoux Luberon"
    assert_select "meta[name=description][content=?]", "Un format pratique."
    assert_select "link[rel=canonical][href=?]", "https://www.spiruline-ventoux-luberon.fr#{shop_product_path(slug: @product.slug)}"
    assert_select "nav a[href=?][aria-current=page]", shop_path
    assert_select ".svl-catalogue-image img[src=?][alt=?][width][height]", @product.image_url, "Photographie du sachet"
    assert_select "dd", "100 g"
    assert_select "dd", "Sachet souple"
    assert_select "#ingredients-heading", "Composition"
    assert_select ".svl-product-details", text: /Composition renseignée/
    assert_select ".svl-product-details", text: /Conservation renseignée/
    assert_select ".svl-product-details script", count: 0
    assert_includes response.body, "&lt;script&gt;"
    assert_select "input[name=quantity][min='1'][step='1'][max='2147483647']"
    assert_select ".svl-catalogue-price", text: "17,50 € TTC"
    data = JSON.parse(css_select("script[type='application/ld+json']").first.text)
    assert_equal @product.image_url, data["image"]
    assert_equal @product.description, data["description"]
    assert_not data.key?("offers")
  end

  test "the four public products and breadcrumbs describe the visible prices and photos when checkout is open" do
    CommercialCheckoutAccess.stub(:open?, true) do
      @products.each do |product|
        get shop_product_path(slug: product.slug)
        assert_response :success
        data, breadcrumb = css_select("script[type='application/ld+json']").map { |node| JSON.parse(node.text) }
        canonical = css_select("link[rel=canonical]").sole["href"]
        photo = css_select(".svl-product-detail__grid img").sole["src"]
        assert_equal "Product", data["@type"]
        assert_equal product.sku, data["sku"]
        assert_equal css_select("h1").sole.text, data["name"]
        assert_equal canonical, data["url"]
        assert_equal "https://www.spiruline-ventoux-luberon.fr#{photo}", data["image"]
        assert_equal css_select("[aria-labelledby='description-heading'] p").map(&:text).join("\n\n"), data["description"]
        assert_equal "BreadcrumbList", breadcrumb["@type"]
        assert_equal css_select(".svl-catalogue-breadcrumb a, .svl-catalogue-breadcrumb [aria-current]").map(&:text),
          breadcrumb["itemListElement"].map { |item| item["name"] }
        assert_equal [ "https://www.spiruline-ventoux-luberon.fr/boutique/", canonical ],
          breadcrumb["itemListElement"].map { |item| item["item"] }
        offer = data.fetch("offers")
        assert_equal [ "Offer", canonical, "EUR", "https://schema.org/InStock" ], offer.values_at("@type", "url", "priceCurrency", "availability")
        assert_select ".svl-product-detail__summary .svl-catalogue-price", text: "#{offer.fetch('price').tr('.', ',')} € TTC"
      end
    end
  end

  test "100 gram paillettes present product details before both lots and keep the shop link" do
    get shop_product_path(slug: @product.slug)
    assert_response :success
    assert_select ".svl-product-details > .row > .col-12.col-lg-7" do
      assert_select "#description-heading", "Ma spiruline, cultivée et récoltée à Pernes-les-Fontaines"
      assert_select "[aria-labelledby='ingredients-heading'] p", "100 % spiruline, sans autre ingrédient."
    end
    assert_select ".svl-product-details > .row > .col-12.col-lg-5 > .svl-product-usage #usage-heading", "Comment consommer ma spiruline ?"
    assert_equal [ "5 g par jour", "Dissolvez les paillettes", "La règle d'or : ne les chauffez pas" ],
      css_select(".svl-product-usage strong").map(&:text)
    assert_select ".svl-purchase-form input[name=quantity][value='1']"
    assert_select ".svl-purchase-form input[type=submit][value='Ajouter au panier']"
    assert_select ".svl-catalogue-shipping", "Livraison à domicile, en Point Relais ou en Locker. Estimation dans le panier."
    assert_select ".svl-product-detail__grid + .svl-product-details + #formats-paillettes" do
      assert_select "#format-quatre-sachets .svl-catalogue-price", "66,00 € TTC"
      assert_select "#lot-dix-sachets .svl-catalogue-price", "150,00 € TTC les dix sachets"
      assert_select "#format-quatre-sachets form[action=?] input[name=quantity][value='4']", cart_items_path
      assert_select "#lot-dix-sachets form[action=?] input[name=quantity][value='10']", cart_items_path
      assert_select "a[href=?]", shop_product_path(slug: @product.slug), count: 0
    end
    assert_select ".svl-product-detail a[href=?]", shop_path, text: "← Tous les produits"

    get shop_path
    assert_select "#produits-unite a[href=?]", shop_product_path(slug: @product.slug), text: "Voir la fiche produit"
  end

  test "Spirathlon shows its own preparation advice with the standard product purchase form" do
    get shop_product_path(slug: @spirathlon.slug)
    assert_response :success
    assert_select "h1 .text-nowrap", "110 g"
    assert_select ".svl-product-detail--compact-mobile .svl-catalogue-price", "25,00 € TTC"
    assert_select ".svl-catalogue-shipping", "Livraison à domicile, en Point Relais ou en Locker. Estimation dans le panier."
    assert_select ".svl-purchase-form input[name=quantity][value='1']"
    assert_select ".svl-product-details .col-12.col-lg-7" do
      assert_select "#description-heading", "La sportive : ma spiruline associée à l'acérola"
      assert_select "[aria-labelledby='description-heading'] p", text: /fixer le fer/
      assert_select "[aria-labelledby='ingredients-heading'] p", "100 g de spiruline et 10 g d'acérola. Sans autre ingrédient."
    end
    assert_select ".svl-product-details .col-12.col-lg-5 > .svl-product-usage" do
      assert_select "#usage-heading", "Comment consommer Spirathlon® ?"
      assert_select "p strong", text: "Dissolvez les paillettes"
      assert_select "p", text: /petite touche acidulée/
    end
    assert_select "#formats-paillettes, #pot-duo-heading", count: 0
  end

  test "100 gram comprimes present their own usage advice without another offer" do
    get shop_product_path(slug: @comprimes.slug)
    assert_response :success
    assert_select "h1", "Spiruline en comprimés — 100 g"
    assert_select ".svl-product-detail--compact-mobile .svl-catalogue-price", "22,50 € TTC"
    assert_select ".svl-catalogue-shipping", "Livraison à domicile, en Point Relais ou en Locker. Estimation dans le panier."
    assert_select ".svl-purchase-form input[name=quantity][value='1']"
    assert_select ".svl-purchase-form input[type=submit][value='Ajouter au panier']"
    assert_select ".svl-product-details .col-12.col-lg-7" do
      assert_select "#description-heading", "La pratique : ma spiruline en comprimés"
      assert_equal @comprimes.description.split("\n\n"), css_select("[aria-labelledby='description-heading'] p").map(&:text)
      assert_select "[aria-labelledby='ingredients-heading'] p", "100 % spiruline, sans autre ingrédient."
    end
    assert_select ".svl-product-details .col-12.col-lg-5 > .svl-product-usage" do
      assert_select "#usage-heading", "Comment prendre ma spiruline en comprimés ?"
      assert_select "p", "Vous pouvez répartir les prises au cours de la journée si vous le souhaitez."
    end
    assert_equal [ "8 comprimés par jour", "un citron fraîchement pressé, dilué dans un peu d'eau" ],
      css_select(".svl-product-usage strong").map(&:text)
    assert_select ".svl-product-details + a[href=?]", shop_path, text: "← Tous les produits"
    assert_select "main a", count: 2
  end

  test "250 gram paillettes share the preparation advice and link to the Duo with its current price" do
    get shop_product_path(slug: @product.slug)
    sachet_advice = css_select(".svl-product-usage").sole.to_html
    assert_select "#pot-duo-heading", count: 0

    get shop_product_path(slug: @pot.slug)
    assert_response :success
    assert_select ".svl-product-details .col-12.col-lg-7" do
      assert_select "#description-heading", "La grande cure : 250 g de spiruline cultivée à ma ferme"
      assert_select "[aria-labelledby='description-heading'] strong", "la grande cure : 2 à 3 mois de spiruline"
      assert_select "[aria-labelledby='ingredients-heading'] p", "100 % spiruline, sans autre ingrédient."
    end
    assert_select ".svl-product-details .col-12.col-lg-5 > .svl-product-usage"
    assert_equal sachet_advice, css_select(".svl-product-usage").sole.to_html
    assert_select ".svl-catalogue-shipping", "Livraison à domicile, en Point Relais ou en Locker. Estimation dans le panier."
    assert_select ".svl-purchase-form input[name=quantity][value='1']"
    assert_select ".svl-product-details + section[aria-labelledby='pot-duo-heading']" do
      assert_select "strong", "Duo de la Ferme : 2 pots de 250 g pour 79 € TTC"
      assert_select "a[href=?]", shop_path(anchor: "duo-de-la-ferme"), text: "Découvrir le Duo de la Ferme"
      assert_select "form", count: 0
    end

    @pot.update!(price_cents: 4001)
    get shop_product_path(slug: @pot.slug)
    assert_select "[aria-labelledby='pot-duo-heading'] strong", "Duo de la Ferme : 2 pots de 250 g pour 80,02 € TTC"
    get shop_path
    assert_select "#duo-de-la-ferme .svl-catalogue-price", /80,02[[:space:]]€ TTC/
  end

  test "missing image description and optional details have clean fallbacks" do
    @product.update!(sku: "SVL-WITHOUT-PHOTO", description: nil, ingredients: nil, storage_instructions: nil)
    get shop_product_path(slug: @product.slug)
    assert_response :success
    assert_select ".svl-catalogue-placeholder, .svl-catalogue-image", count: 0
    assert_select "#description-heading, #ingredients-heading, #storage-heading", count: 0
    @product.update!(image_url: "https://example.com/photo.jpg", image_alt: "")
    get shop_product_path(slug: @product.slug)
    assert_select ".svl-catalogue-image img[alt=?]", @product.name
  end

  test "inactive and missing slug pages return 404 even with a public preview parameter or admin login" do
    @product.update!(active: false)
    [ nil, users(:admin) ].each do |user|
      sign_in user if user
      get shop_product_path(slug: @product.slug), params: { preview: true }
      assert_response :not_found
      assert_not_includes response.body, @product.name
    end
    get shop_product_path(slug: "absent")
    assert_response :not_found
  end

  test "active temporarily unavailable product stays visible with badges and disabled purchase controls" do
    @product.update!(temporarily_unavailable: true)
    get shop_path
    assert_select "#shop-product-#{@product.id}" do
      assert_select ".svl-availability", text: /Temporairement indisponible/
      assert_select "button[disabled]", text: "Temporairement indisponible"
      assert_select "form", count: 0
    end
    CommercialCheckoutAccess.stub(:open?, true) { get shop_product_path(slug: @product.slug) }
    assert_response :success
    assert_select ".svl-availability", text: /Temporairement indisponible/
    data = JSON.parse(css_select("script[type='application/ld+json']").first.text)
    assert_equal "https://schema.org/OutOfStock", data.dig("offers", "availability")
    assert_select "button[disabled]", text: "Temporairement indisponible"
    assert_select "form[action=?]", cart_items_path, count: 0
    get root_path
    assert_select "#boutique .svl-availability", text: /Temporairement indisponible/
    assert @product.reload.active?
  end

  test "temporary unavailability does not publish inactive references" do
    @product.update!(active: false, temporarily_unavailable: true)
    get shop_path
    assert_select "#shop-product-#{@product.id}", count: 0
    get shop_product_path(slug: @product.slug)
    assert_response :not_found
    assert_not @product.reload.active?
  end

  test "duo adds two pots to the existing line with server prices and no separate product" do
    @pot.update!(price_cents: 4001)
    get root_path
    assert_select ".svl-home-duo a[href=?]", shop_path(anchor: "duo-de-la-ferme")
    assert_select ".svl-home-duo strong", text: "80,02 € TTC"
    assert_equal %w[SVL-PAIL-P250 SVL-PAIL-S100 SVL-COMP-100 SVL-SPIRATHLON-110].map { |sku|
      shop_product_path(slug: @products.find { |product| product.sku == sku }.slug)
    }, css_select("#boutique .svl-product-card h3 a").map { |link| link["href"] }
    get shop_path
    assert_select "#duo-de-la-ferme" do
      assert_select ".svl-catalogue-price", text: /80,02[[:space:]]€ TTC/
      assert_select "form[action=?] input[name=quantity][value='2']", cart_items_path
    end
    count = Product.count
    post cart_items_path, params: { product_id: @pot.id, quantity: 1 }
    post cart_items_path, params: { product_id: @pot.id, quantity: 2, price_cents: 1, total_cents: 1 }
    assert_redirected_to cart_path
    follow_redirect!
    assert_select "#cart-product-#{@pot.id} input[name=quantity][value='3']"
    assert_select "#cart-subtotal", "120,03 €"
    assert_equal count, Product.count
  end

  test "duo hides inactive pots and disables unavailable pots without adding a pack" do
    @pot.update!(temporarily_unavailable: true)
    get shop_path
    assert_select "#duo-de-la-ferme" do
      assert_select ".svl-availability", text: /Temporairement indisponible/
      assert_select "button[disabled]"
      assert_select "form", count: 0
    end
    post cart_items_path, params: { product_id: @pot.id, quantity: 2 }
    follow_redirect!
    assert_select "tbody tr", count: 0
    @pot.update!(active: false)
    get shop_path
    assert_select "#duo-de-la-ferme", count: 0
  end

  test "paillettes lot is distinct and applies server pricing through quantity edits" do
    get shop_path
    assert_select "#lot-dix-sachets" do
      assert_select ".svl-catalogue-price", text: /150[[:space:]]€ TTC/
      assert_select "p", text: /1[[:space:]]kg au total/
      assert_select "form[action=?] input[name=quantity][value='10']", cart_items_path
    end
    assert_select "#format-quatre-sachets" do
      assert_select "h3", text: /4[[:space:]]sachets de paillettes/
      assert_select ".svl-catalogue-price", text: /66[[:space:]]€ TTC/
      assert_select ".svl-sachet-format__unit-price", text: /16,50[[:space:]]€ \/[[:space:]]100[[:space:]]g/
      assert_select ".svl-duo__delivery", text: "Livraison offerte, même à domicile !"
      assert_select "form[action=?] input[name=quantity][value='4']", cart_items_path
      assert_select ".svl-availability", count: 0
      assert_select ".svl-shop-offer-note", text: "70 € achetés séparément"
      assert_select ".svl-shop-saving", text: "4 € d'économie"
    end
    assert_select "#duo-de-la-ferme .svl-catalogue-price", text: /79[[:space:]]€ TTC/
    assert_no_difference [ "Product.count", "PricingRule.count" ] do
      post cart_items_path, params: { product_id: @product.id, quantity: 10, price_cents: 1, discount_cents: 999999 }
    end
    follow_redirect!
    assert_select "#cart-subtotal", "150,00 €"
    assert_select ".line-total", "150,00 €"
    assert_select "#cart-product-#{@product.id}", text: /Tarif par lots de 10 appliqué.*25,00 €/
    { 4 => "66,00 €", 9 => "157,50 €", 11 => "167,50 €", 20 => "300,00 €" }.each do |quantity, total|
      patch cart_item_path(@product), params: { quantity: quantity }
      follow_redirect!
      assert_select "#cart-subtotal", total
      assert_select "#cart-loyalty-delivery", count: quantity == 4 ? 1 : 0
    end
    assert_select "#checkout-closed", text: /fermé/
  end

  test "a mixed cart keeps loyalty delivery while the paillettes quantity is exactly four" do
    post cart_items_path, params: { product_id: @product.id, quantity: 4 }
    post cart_items_path, params: { product_id: @pot.id, quantity: 1 }
    follow_redirect!
    assert_select "#cart-subtotal", "105,50 €"
    assert_select "#cart-product-#{@product.id} .line-total", "66,00 €"
    assert_select "#cart-loyalty-delivery"
    assert_select "#cart-total-home, #cart-total-relay", text: "105,50 €", count: 2

    patch cart_item_path(@product), params: { quantity: 5 }
    follow_redirect!
    assert_select "#cart-loyalty-delivery", count: 0
    assert_select "#cart-total-home", text: "132,90 €"
    assert_select "#cart-total-relay", text: "127,00 €"

    patch cart_item_path(@product), params: { quantity: 4 }
    follow_redirect!
    assert_select "#cart-total-home, #cart-total-relay", text: "105,50 €", count: 2
  end

  test "paillettes lot respects inactive unavailable and preview states" do
    @product.update!(temporarily_unavailable: true)
    get shop_path
    assert_select "#lot-dix-sachets button[disabled]"
    assert_select "#lot-dix-sachets form", count: 0
    assert_select "#format-quatre-sachets button[disabled]"
    assert_select "#format-quatre-sachets form", count: 0
    sign_in users(:admin)
    get preview_admin_product_path(@product)
    assert_select "#lot-dix-sachets button[disabled]", text: "Achat désactivé en prévisualisation"
    assert_select "#lot-dix-sachets form", count: 0
    assert_select "#format-quatre-sachets button[disabled]", text: "Achat désactivé en prévisualisation"
    assert_select "#format-quatre-sachets form", count: 0
    @product.update!(active: false)
    get shop_path
    assert_select "#lot-dix-sachets", count: 0
    assert_select "#format-quatre-sachets", count: 0
  end
end
