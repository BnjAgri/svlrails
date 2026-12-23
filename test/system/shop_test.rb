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
      within ".svl-catalogue-intro" do
        assert_selector "h2", text: "Point Relais ou Locker Mondial Relay"
        assert_selector ".svl-catalogue-price", text: "3,50 € TTC"
        assert_selector ".svl-cart-badge", text: /offerte dès 60 €/i
        assert_text "de produits après remise"
        assert_text "24 h/24 et 7 j/7"
        assert_text "Livraison à domicile · 5,90 € TTC"
        assert_link "Pourquoi ai-je choisi Mondial Relay ?", href: questions_path(anchor: "mondial-relay")
        assert_link "Voir mon panier →", href: cart_path
      end
      assert_selector ".svl-catalogue-card", count: 4
      assert_no_selector ".svl-catalogue-placeholder"
      assert_selector "#produits-unite .svl-catalogue-image img", count: 4
      assert_selector "#duo-de-la-ferme img[alt='Les deux pots de 250 g du Duo de la ferme']"
      assert_selector "#shop-product-#{@pot.id} img[alt^='Un pot de spiruline']"
      assert_selector "#shop-product-#{@product.id} .svl-availability", text: "Temporairement indisponible"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Shop overflow at #{width}px"
      page.save_screenshot("/tmp/svl21g-shop-#{width}.png") if [ 390, 1440 ].include?(width)
      click_link "Pourquoi ai-je choisi Mondial Relay ?"
      assert_selector "h2#mondial-relay", text: "Pourquoi ai-je choisi Mondial Relay ?"
      assert_current_path questions_path
      visit shop_url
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

  test "shop formats add the announced quantities and prices on mobile and desktop" do
    assert_no_difference [ "Product.count", "Order.count", "StripeCheckoutAttempt.count" ] do
      [ 390, 1440 ].each do |width|
        page.current_window.resize_to(width, 1000)
        visit shop_url
        assert_selector "#duo-de-la-ferme", text: "Livraison offerte en Point Relais ou Locker Mondial Relay."
        assert page.evaluate_script("document.querySelector('#duo-de-la-ferme').compareDocumentPosition(document.querySelector('#formats-paillettes')) & Node.DOCUMENT_POSITION_FOLLOWING") != 0
        assert page.evaluate_script("document.querySelector('#formats-paillettes').compareDocumentPosition(document.querySelector('#produits-unite')) & Node.DOCUMENT_POSITION_FOLLOWING") != 0
        page.execute_script("document.querySelectorAll('img[loading=lazy]').forEach(image => image.loading = 'eager')")
        page.evaluate_async_script("const done = arguments[arguments.length - 1]; Promise.all(Array.from(document.images).map(image => image.decode())).then(done)")
        page.document.synchronize do
          assert_equal 0, page.evaluate_script("Array.from(document.images).filter(image => !image.complete || image.naturalWidth === 0).length")
        end
        page.execute_script("return document.fonts.ready")
        all("#produits-unite .svl-catalogue-image img").each do |image|
          image.scroll_to(:center)
        end
        page.execute_script("window.scrollTo(0, 0)")
        page.evaluate_async_script("const done = arguments[arguments.length - 1]; requestAnimationFrame(() => requestAnimationFrame(done))")
        screenshot = page.driver.browser.execute_cdp("Page.captureScreenshot", captureBeyondViewport: true,
          clip: { x: 0, y: 0, width: width, height: page.evaluate_script("document.documentElement.scrollHeight"), scale: 1 })
        File.binwrite(Rails.root.join("docs/screenshots/boutique-b10/boutique-#{width}.png"), Base64.decode64(screenshot.fetch("data")))
        [
          [ "#duo-de-la-ferme", "Ajouter le Duo — 2 pots", @pot, 2, "79,00 €" ],
          [ "#lot-dix-sachets", "Ajouter les 10 sachets au panier", @product, 10, "150,00 €" ],
          [ "#format-quatre-sachets", "Ajouter les 4 sachets au panier", @product, 4, "66,00 €" ],
          [ "#shop-product-#{@pot.id}", "Ajouter 1 pot", @pot, 1, "39,50 €" ],
          [ "#shop-product-#{@product.id}", "Ajouter 1 sachet", @product, 1, "17,50 €" ]
        ].each do |selector, button, product, quantity, price|
          visit shop_url
          within(selector) { click_button button }
          assert_selector "#cart-product-#{product.id} input[name=quantity][value='#{quantity}']"
          assert_selector "#cart-product-#{product.id} .line-total", text: price
          assert_selector "#cart-subtotal", text: price
          assert_button "Commander", disabled: true
          assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Cart overflow at #{width}px"
          click_button "Vider le panier"
          assert_text "Votre panier est vide."
        end
      end
    end
  ensure
    page.current_window.resize_to(1400, 1000)
  end

  test "inactive catalogue stays empty and administrator preview never offers purchase" do
    Product.update_all(active: false)
    visit shop_url
    assert_text "Vente directe au marché"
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

  test "product becoming unavailable stays removable from the closed cart" do
    visit shop_product_url(slug: @product.slug)
    click_button "Ajouter au panier"
    assert_selector "#cart-product-#{@product.id} input[value='1']"
    @product.update!(temporarily_unavailable: true)
    assert_no_difference "Order.count" do
      visit cart_url
      assert_text "Produit indisponible"
      assert_selector "button[disabled]", text: "Commander"
      assert_no_selector "a[href^='/checkout'], form[action^='/checkout']"
      within "#cart-product-#{@product.id}" do
        assert_no_selector "input[name=quantity]"
        click_button "Supprimer"
      end
      assert_text "Votre panier est vide."
    end
  end
end
