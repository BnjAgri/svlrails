require "application_system_test_case"

class ShopTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  setup do
    @products = YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml")).map do |attributes|
      Product.create!(attributes.merge("active" => true))
    end
    @pot = @products.find { |product| product.sku == "SVL-PAIL-P250" }
    @product = @products.first
  end

  test "shop and unavailable product pages are readable responsive and keyboard accessible" do
    @product.update!(temporarily_unavailable: true)
    page.current_window.resize_to(1440, 1100)
    visit root_url
    find("#public-navigation a[href='#{shop_path}']").send_keys(:enter)
    assert_current_path shop_path
    [ 320, 390, 768, 1440 ].each do |width|
      page.current_window.resize_to(width, 1100)
      visit shop_url
      assert_selector "h1", count: 1
      assert_selector ".svl-catalogue-card", count: 4
      assert_selector ".svl-catalogue-placeholder", count: 4
      assert_selector "#shop-product-#{@product.id} .svl-availability", text: "Temporairement indisponible"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Shop overflow at #{width}px"
      page.save_screenshot("/tmp/svl21g-shop-#{width}.png") if [ 390, 1440 ].include?(width)
      within "#shop-product-#{@product.id} h2" do
        find("a").send_keys(:enter)
      end
      assert_current_path shop_product_path(slug: @product.slug)
      assert_selector "h1", text: @product.name
      assert_selector ".svl-availability", text: "Temporairement indisponible"
      assert_selector "button[disabled]", text: "Temporairement indisponible"
      assert_no_selector "form[action='#{cart_items_path}']"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Product overflow at #{width}px"
      page.save_screenshot("/tmp/svl21g-product-#{width}.png") if [ 390, 1440 ].include?(width)
    end
  ensure
    page.current_window.resize_to(1400, 1000)
  end

  test "product quantity and duo use the existing cart and database prices" do
    visit shop_product_url(slug: @pot.slug)
    fill_in "Quantité", with: 1
    click_button "Ajouter au panier"
    assert_selector "#cart-product-#{@pot.id} input[value='1']"
    click_link "Continuer mes achats"
    within "#duo-de-la-ferme" do
      assert_text "79,00 €"
      click_button "Ajouter le Duo au panier"
    end
    assert_selector "#cart-product-#{@pot.id} input[value='3']"
    assert_selector "#cart-subtotal", text: "118,50 €"
  end

  test "inactive catalogue stays empty and administrator preview never offers purchase" do
    Product.update_all(active: false)
    visit shop_url
    assert_text "Le catalogue se prépare"
    assert_no_selector ".svl-catalogue-card"
    sign_in users(:admin)
    visit admin_products_url
    within "tbody tr", text: @product.name do
      click_link "Prévisualiser"
    end
    assert_text "Prévisualisation administrateur — produit inactif"
    assert_selector "button[disabled]", text: "Achat désactivé en prévisualisation"
    assert_no_selector "form[action='#{cart_items_path}']"
    assert_not @product.reload.active?
  end

  test "product becoming unavailable after adding cannot create a command from the checkout form" do
    visit shop_product_url(slug: @product.slug)
    click_button "Ajouter au panier"
    # Legacy contract remains covered independently of the closed commercial CTA.
    visit new_checkout_url
    @product.update!(temporarily_unavailable: true)
    fill_in "Email", with: "guest@example.test"
    fill_in "First name", with: "Guest"
    fill_in "Last name", with: "Visitor"
    fill_in "Address", with: "1 Example Street"
    fill_in "Postcode", with: "75001"
    fill_in "City", with: "Paris"
    assert_no_difference "Order.count" do
      click_button "Create order"
      assert_selector ".alert-danger", text: "Un produit est indisponible. Veuillez modifier votre panier avant de valider la commande."
    end
    click_link "Review cart"
    assert_text "Produit indisponible"
  end
end
