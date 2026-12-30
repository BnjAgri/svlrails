require "application_system_test_case"
require "minitest/mock"

class CartSystemTest < ApplicationSystemTestCase
  setup do
    @products = YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml")).to_h do |attributes|
      product = Product.create!(attributes.merge("active" => true))
      [ product.sku, product ]
    end
  end

  test "cart remains readable and counts units through Turbo visits on mobile and desktop" do
    [ [ 390, 844 ], [ 1440, 1000 ] ].each do |width, height|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
        width: width, height: height, deviceScaleFactor: 1, mobile: false)
      visit cart_url
      assert_equal [ width, height ], page.evaluate_script("[window.innerWidth, window.innerHeight]")
      assert_text "Votre panier est vide."
      assert_cart_quantity(0)
      assert_cart_layout(width)
      visit shop_url
      page.execute_script("window.svlCartTurboProbe = true")
      within("#duo-de-la-ferme") { click_button "Ajouter le Duo — 2 pots" }
      assert_current_path cart_path
      assert_selector "#cart-subtotal", exact_text: "79,00 €"
      assert_selector "#cart-total-relay", exact_text: "79,00 €"
      assert_selector "#cart-total-home", exact_text: "84,90 €"
      assert_selector ".svl-cart-delivery-recommended", text: /Recommandé.*Point Relais ou Locker.*port offert/m
      assert_button "Commander", disabled: true
      assert_text "Les commandes en ligne sont actuellement fermées."
      assert_cart_quantity(2)
      assert_cart_layout(width)
      assert page.evaluate_script("window.svlCartTurboProbe"), "The cart should use Turbo navigation"

      go_back
      assert_current_path shop_path
      assert_cart_quantity(2)
      find(".svl-navbar-basket").click
      assert_current_path cart_path
      click_button "Vider le panier"
      assert_cart_quantity(0)
      assert_link "Ajouter d’autres produits", href: shop_path
      click_link "Ajouter d’autres produits"
      assert_current_path shop_path
      within("#format-quatre-sachets") { click_button "Ajouter les 4 sachets au panier" }
      assert_current_path cart_path
      assert_selector "#cart-subtotal", exact_text: "66,00 €"
      assert_selector "#cart-total-relay", exact_text: "66,00 €"
      assert_selector "#cart-total-home", exact_text: "66,00 €"
      assert_selector "#cart-loyalty-delivery"
      assert_cart_quantity(4)

      within(".svl-cart-summary") { click_link "Ajouter d’autres produits" }
      assert_current_path shop_path
      pot = @products.fetch("SVL-PAIL-P250")
      within("#shop-product-#{pot.id}") { click_button "Ajouter 1 pot" }
      assert_current_path cart_path
      assert_selector "#cart-subtotal", exact_text: "105,50 €"
      assert_selector "#cart-total-relay", exact_text: "105,50 €"
      assert_selector "#cart-total-home", exact_text: "105,50 €"
      assert_selector "#cart-loyalty-delivery"
      assert_selector ".svl-cart-line img", count: 2
      assert_text "Tarif fidélité appliqué pour les quatre sachets."
      assert_no_text "Sachet souple — 100 g"
      assert_no_text "Pot rigide en PEHD alimentaire — 250 g"
      assert_link "Conditions générales de vente et rétractation", href: terms_path
      assert_cart_quantity(5)
      assert_cart_layout(width)
      capture_cart(width, height)

      within("#cart-product-#{pot.id}") do
        fill_in "quantity-#{pot.id}", with: 2
        click_button "Modifier"
      end
      assert_selector "#cart-subtotal", exact_text: "145,00 €"
      assert_selector "#cart-total-home", exact_text: "145,00 €"
      assert_cart_quantity(6)
      sachet = @products.fetch("SVL-PAIL-S100")
      within("#cart-product-#{sachet.id}") { click_button "Supprimer" }
      assert_no_selector "#cart-product-#{sachet.id}"
      assert_selector "#cart-total-home", exact_text: "84,90 €"
      assert_selector "#cart-total-relay", exact_text: "79,00 €"
      assert_no_selector "#cart-loyalty-delivery"
      assert_cart_quantity(2)
      click_button "Vider le panier"
      assert_text "Votre panier est vide."
      assert_cart_quantity(0)
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  test "open cart uses the product CTA style and aligns the quantity controls at both widths" do
    CommercialCheckoutAccess.stub(:open?, true) do
      [ [ 390, 844 ], [ 1440, 1000 ] ].each do |width, height|
        page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
          width: width, height: height, deviceScaleFactor: 1, mobile: false)
        pot = @products.fetch("SVL-PAIL-P250")
        visit shop_product_url(slug: pot.slug)
        product_cta_colors = button_colors(".svl-purchase-form .svl-shop-button")
        click_button "Ajouter au panier"
        assert_current_path cart_path
        assert_selector ".svl-cart-delivery-recommended #cart-total-relay", exact_text: "43,00 €"
        assert_selector "#cart-total-home", exact_text: "45,40 €"
        assert_text "Encore 20,50 € de produits pour bénéficier du retrait offert."
        assert_link "Commander", href: commercial_checkout_path
        assert_selector ".svl-cart-summary .svl-shop-button + .svl-shop-link", text: "Ajouter d’autres produits"
        assert_no_selector "#checkout-closed"
        find("h1").hover
        assert_equal product_cta_colors, button_colors(".svl-cart-summary .svl-shop-button")
        assert_equal "rgb(255, 255, 255)", product_cta_colors.last
        assert page.evaluate_script(<<~JS)
          (() => {
            const button = document.querySelector(".svl-cart-summary .svl-shop-button");
            return button.getBoundingClientRect().width === button.parentElement.getBoundingClientRect().width;
          })()
        JS
        assert page.evaluate_script(<<~JS)
          (() => {
            const input = document.querySelector(".svl-cart-quantity input[type=number]").getBoundingClientRect();
            const button = document.querySelector(".svl-cart-quantity button[type=submit]");
            const rect = button.getBoundingClientRect();
            const style = getComputedStyle(button);
            return input.top === rect.top && input.height === rect.height &&
              style.alignItems === "center" && style.justifyContent === "center";
          })()
        JS
        within("#cart-product-#{pot.id}") do
          fill_in "quantity-#{pot.id}", with: 2
          click_button "Modifier"
        end
        assert_selector "#cart-subtotal", exact_text: "79,00 €"
        capture_cart(width, height)
        click_button "Vider le panier"
        assert_text "Votre panier est vide."
      end
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  private

  def button_colors(selector)
    page.evaluate_script(<<~JS, selector)
      (() => {
        const style = getComputedStyle(document.querySelector(arguments[0]));
        return [style.backgroundColor, style.color];
      })()
    JS
  end

  def assert_cart_quantity(quantity)
    within("nav[aria-label='Navigation principale']") do
      units = quantity > 1 ? "unités" : "unité"
      assert_selector "a[href='#{cart_path}']", count: 1, visible: :all
      assert_selector "a[href='#{cart_path}'][aria-label='Panier, #{quantity} #{units}']", count: 1
      if quantity.zero?
        assert_no_selector ".svl-cart-badge"
      else
        assert_selector ".svl-cart-badge", exact_text: quantity.to_s
      end
    end
  end

  def assert_cart_layout(width)
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Cart overflow at #{width}px"
    aligned = page.evaluate_script(<<~JS)
      (() => {
        const list = document.querySelector(".svl-cart section").getBoundingClientRect();
        const summary = document.querySelector(".svl-cart aside").getBoundingClientRect();
        return list.right <= summary.left && list.top === summary.top;
      })()
    JS
    assert_equal width >= 992, aligned
  end

  def capture_cart(width, height)
    directory = ENV["SVL_CART_SCREENSHOTS"]
    return if directory.blank?

    page.execute_script("window.scrollTo(0, 0)")
    find(".svl-cart h1").hover
    page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1];
      document.querySelectorAll("img[loading=lazy]").forEach(image => image.loading = "eager");
      Promise.allSettled([
        document.fonts.ready,
        ...Array.from(document.images, image => image.decode()),
        ...document.getAnimations().map(animation => animation.finished)
      ]).then(done);
    JS
    assert_equal 0, page.evaluate_script("Array.from(document.images).filter(image => !image.complete || image.naturalWidth === 0).length")
    screenshot = page.driver.browser.execute_cdp("Page.captureScreenshot", captureBeyondViewport: true,
      clip: { x: 0, y: 0, width: width, height: page.evaluate_script("document.documentElement.scrollHeight"), scale: 1 })
    File.binwrite(File.join(directory, "panier-#{width}x#{height}.png"), Base64.decode64(screenshot.fetch("data")))
  end
end
