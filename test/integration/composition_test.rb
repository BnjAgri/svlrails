require "test_helper"

class CompositionTest < ActionDispatch::IntegrationTest
  test "historical composition URL serves the public editorial page and local assets" do
    spirathlon = Product.create!(name: "Spirathlon®", slug: "spirathlon", sku: Product::SPIRATHLON_SKU,
      price_cents: 2700, net_weight_grams: 110)
    assert_equal "/composition/", composition_path
    get "/composition/"
    assert_response :success
    assert_select "body.svl-public"
    assert_select "header.svl-header"
    assert_select "footer.svl-footer a[href=?]", shop_path
    assert_select "nav a[href=?][aria-current=page]", composition_path, text: "C’est quoi ?"
    assert_select "h1", count: 1, text: "La spiruline, c'est quoi ?"
    assert_select ".svl-composition h2", count: 4
    assert_select "#cible-vitamines", count: 1
    assert_select "#cible-spirathlon", count: 1
    assert_select "#cible-composition", count: 1
    assert_select ".svl-composition a[href='#cible-composition']"
    assert_select ".svl-composition-order[href=?]", root_path(anchor: "boutique"), text: "Commander"
    assert_select ".svl-composition a[href=?]", consumption_path, text: "COMMENT LA CONSOMMER ?"
    assert_select ".svl-composition a[href=?]", farm_path, text: "le site de production"
    assert_select "#cible-vitamines + .svl-composition-card__body", text: /basse température.*paillettes.*comprimés/
    assert_select "#cible-composition + section #cible-spirathlon"
    assert_select "#cible-spirathlon + .svl-composition-card__body" do
      assert_select "strong", "90 % de spiruline et 10 % d’acérola"
      assert_select "strong", "5 g apporte 90 mg de vitamine C"
      assert_select "p", text: /alimentation variée et équilibrée/
      assert_select "p", text: "110 g · 27 € TTC"
      assert_select "a[href=?]", shop_product_path(slug: spirathlon.slug), "Découvrir Spirathlon®"
    end
    assert_no_match(/combler une grande partie des carences|garantit.*toutes les vitamines|dose conseillée/i, css_select(".svl-composition").first.text)
    assert_select "title", text: "C'est quoi ? | Spiruline Ventoux Luberon"
    assert_select "meta[name=description]", count: 1
    assert_select "link[rel=canonical]", count: 1
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/composition/']"
    assert_no_match(/\[\/?et_pb_|<o:p|html_safe/, response.body)

    images = css_select(".svl-composition img")
    assert_equal 5, images.size
    %w[compo.png paillettes.png label.png compo2.png sport.png].zip(images).each do |filename, image|
      assert_equal ActionController::Base.helpers.asset_path("legacy/#{filename}"), image["src"]
      assert image["alt"].present?
      get image["src"]
      assert_response :success
      assert_equal "image/png", response.media_type
    end
  end

  test "canonical is stable for the URL without a slash and does not leak to the homepage" do
    get "/composition"
    assert_response :success
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/composition/']", count: 1
    get root_path
    assert_response :success
    assert_select "link[rel=canonical]", count: 1
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/']", count: 1
  end
end
