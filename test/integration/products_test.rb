require "test_helper"

class ProductsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @products = YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml")).map do |attributes|
      Product.create!(attributes.merge("active" => true))
    end
    @product = @products.first
    @pot = @products.find { |product| product.sku == "SVL-PAIL-P250" }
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
      assert_select ".svl-catalogue-price", text: "39,50 € TTC"
      assert_select "a[href=?]", shop_product_path(slug: @pot.slug), minimum: 1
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
    get shop_product_path(slug: @product.slug)
    assert_response :success
    assert_select ".svl-availability", text: /Temporairement indisponible/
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
    assert_select ".svl-home-duo strong", text: "2 × 250 g · 80,02 € TTC"
    assert_equal %w[SVL-PAIL-P250 SVL-PAIL-S100 SVL-COMP-100 SVL-SPIRATHLON-110].map { |sku|
      shop_product_path(slug: @products.find { |product| product.sku == sku }.slug)
    }, css_select("#boutique .svl-product-card h3 a").map { |link| link["href"] }
    get shop_path
    assert_select "#duo-de-la-ferme" do
      assert_select ".svl-catalogue-price", text: "80,02 € TTC les deux pots"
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
      assert_select ".svl-catalogue-price", text: "150,00 € TTC les dix sachets"
      assert_select ".svl-sachet-format__unit-price", text: "150,00 €/kg"
      assert_select "p", text: /Économisez 25,00 €/
      assert_select "form[action=?] input[name=quantity][value='10']", cart_items_path
    end
    assert_select "#format-quatre-sachets" do
      assert_select ".svl-catalogue-price", text: "70,00 € TTC les quatre sachets"
      assert_select "form[action=?] input[name=quantity][value='4']", cart_items_path
      assert_select ".svl-availability", count: 0
      assert_select "p", text: /Économisez|remise|meilleur prix/i, count: 0
    end
    assert_select "#duo-de-la-ferme .svl-catalogue-price", text: "79,00 € TTC les deux pots"
    assert_no_difference [ "Product.count", "PricingRule.count" ] do
      post cart_items_path, params: { product_id: @product.id, quantity: 10, price_cents: 1, discount_cents: 999999 }
    end
    follow_redirect!
    assert_select "#cart-subtotal", "150,00 €"
    assert_select ".line-total", "150,00 €"
    assert_select "#cart-product-#{@product.id}", text: /Tarif par lots de 10 appliqué.*25,00 €/
    { 4 => "70,00 €", 9 => "157,50 €", 11 => "167,50 €", 20 => "300,00 €" }.each do |quantity, total|
      patch cart_item_path(@product), params: { quantity: quantity }
      follow_redirect!
      assert_select "#cart-subtotal", total
    end
    assert_select "#checkout-closed", text: /fermé/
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
