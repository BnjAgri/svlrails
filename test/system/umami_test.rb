require "application_system_test_case"
require_relative "../support/umami_browser"

class UmamiTest < ApplicationSystemTestCase
  include UmamiBrowser

  test "only public Turbo visits and successful adds reach Umami with clean paths" do
    product = Product.create!(YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml")).first.merge("active" => true))
    simulate_umami do
      visit root_path(utm_source: "newsletter", utm_medium: "private", token: "private")
      assert_equal [ "/?utm_source=newsletter" ], page.evaluate_script("metrics.filter(m => m.name !== 'home_shop_view').map(m => m.url)")
      find("nav .svl-navbar-shop[href='#{shop_path}']").click
      assert_current_path shop_path
      page.execute_script("window.holdCartEvent = true")
      within("#shop-product-#{product.id}") { click_button "Ajouter 1 sachet" }
      assert_selector "#cart-product-#{product.id}"
      assert_equal [ "/?utm_source=newsletter", shop_path, "view_shop", "add_to_cart" ],
        page.evaluate_script("metrics.filter(m => m.name !== 'home_shop_view').map(m => m.name || m.url)")
      page.evaluate_async_script(<<~JS)
        const done = arguments[0]
        window.releaseCartEvent()
        const wait = setInterval(() => {
          if (metrics.some(event => event.name === "view_cart")) {
            clearInterval(wait)
            done()
          }
        }, 10)
      JS
      assert_equal [ "/?utm_source=newsletter", shop_path, "view_shop", "add_to_cart", cart_path, "view_cart" ],
        page.evaluate_script("metrics.filter(m => m.name !== 'home_shop_view').map(m => m.name || m.url)")
      assert_equal({ "product" => product.sku, "quantity" => 1, "source" => "shop", "amount_eur" => product.price_cents.fdiv(100) },
        page.evaluate_script("metrics.find(m => m.name === 'add_to_cart').data"))
      assert_equal 1, page.evaluate_script("new Set(metrics.map(m => m.screen)).size")
      assert_equal page.evaluate_script("window.screen.width + 'x' + window.screen.height"), page.evaluate_script("metrics[0].screen")
      page.go_back
      assert_selector "h1", text: "La boutique de la ferme"
      page.go_forward
      assert_selector "#cart-product-#{product.id}"
      assert_equal 6, page.evaluate_script("metrics.filter(m => m.name !== 'home_shop_view').length")
      page.refresh
      assert_selector "#cart-product-#{product.id}"
      assert_empty page.evaluate_script("metrics")
      visit new_user_session_path
      assert_no_selector "[data-umami-site]", visible: :all
      assert_empty page.evaluate_script("metrics")
      visit admin_root_path
      assert_no_selector "[data-umami-site]", visible: :all
      assert_empty page.evaluate_script("metrics")
    end
  end

  test "homepage measures the main CTA and the visible shop only once" do
    Product.create!(YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml")).first.merge("active" => true))
    simulate_umami do
      visit root_path
      assert_equal "/", page.evaluate_script("metrics[0]?.url")
      page.execute_script("document.querySelector('#boutique').scrollIntoView()")
      page.document.synchronize do
        assert_equal 1, page.evaluate_script("metrics.filter(m => m.name === 'home_shop_view').length")
      end
      page.execute_script("window.scrollTo(0, 0)")
      page.execute_script("window.svlHomeTurboProbe = true")
      find("[data-home-shop-click]").click
      assert_current_path shop_path
      assert page.evaluate_script("window.svlHomeTurboProbe")
      page.document.synchronize do
        assert_equal [ "/", "home_shop_view", "home_shop_click", shop_path, "view_shop" ],
          page.evaluate_script("metrics.map(m => m.name || m.url)")
      end
      page.execute_script("localStorage.setItem('umami.disabled', '1')")
      visit shop_path
      assert_empty page.evaluate_script("metrics")
    end
  end

  test "a product visit is measured but a rejected add emits no transaction" do
    product = Product.create!(YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml")).first.merge("active" => true))
    simulate_umami do
      visit shop_product_path(product.slug)
      assert_equal({ "product" => product.sku }, page.evaluate_script("metrics.find(m => m.name === 'view_product')?.data"))
      # Use the normal form submission but let Rails reject the quantity.
      page.execute_script("document.querySelector('.svl-purchase-form').noValidate = true")
      fill_in "Quantité", with: 0
      click_button "Ajouter au panier"
      assert_text "La quantité doit être au moins égale à 1."
      assert_equal [ shop_product_path(product.slug), "view_product", cart_path, "view_cart" ],
        page.evaluate_script("metrics.map(m => m.name || m.url)")
    end
  end

  test "adding a lot from its product page records the source, offer and price" do
    product = Product.create!(YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml")).first.merge("active" => true))
    simulate_umami do
      visit shop_product_path(product.slug)
      click_button "Ajouter les 10 sachets au panier"
      assert_selector "#cart-subtotal", text: "150,00 €"
      assert_equal({ "product" => "SVL-PAIL-S100", "quantity" => 10, "source" => "product", "offer" => "lot_10", "amount_eur" => 150 },
        page.evaluate_script("metrics.find(m => m.name === 'add_to_cart')?.data"))
    end
  end
end
