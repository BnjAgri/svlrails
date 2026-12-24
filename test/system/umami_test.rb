require "application_system_test_case"
require_relative "../support/umami_browser"

class UmamiTest < ApplicationSystemTestCase
  include UmamiBrowser

  test "only public Turbo visits and successful adds reach Umami with clean paths" do
    product = Product.create!(YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml")).first.merge("active" => true))
    simulate_umami do
      visit root_path(utm_source: "newsletter", utm_medium: "private", token: "private")
      assert_equal [ "/?utm_source=newsletter" ], page.evaluate_script("metrics.map(m => m.url)")
      find("#public-navigation a[href='#{shop_path}']").click
      assert_current_path shop_path
      page.execute_script("window.holdCartEvent = true")
      within("#shop-product-#{product.id}") { click_button "Ajouter 1 sachet" }
      assert_selector "#cart-product-#{product.id}"
      assert_equal [ "/?utm_source=newsletter", shop_path, "add_to_cart" ],
        page.evaluate_script("metrics.map(m => m.name || m.url)")
      page.evaluate_async_script(<<~JS)
        const done = arguments[0]
        window.releaseCartEvent()
        const wait = setInterval(() => {
          if (metrics.some(event => event.url === "#{cart_path}" && !event.name)) {
            clearInterval(wait)
            done()
          }
        }, 10)
      JS
      assert_equal [ "/?utm_source=newsletter", shop_path, "add_to_cart", cart_path ],
        page.evaluate_script("metrics.map(m => m.name || m.url)")
      assert_equal product.sku, page.evaluate_script("metrics.find(m => m.name === 'add_to_cart').data.product")
      assert_equal 1, page.evaluate_script("new Set(metrics.map(m => m.screen)).size")
      assert_equal page.evaluate_script("window.screen.width + 'x' + window.screen.height"), page.evaluate_script("metrics[0].screen")
      visit new_user_session_path
      assert_no_selector "[data-umami-site]", visible: :all
      assert_empty page.evaluate_script("metrics")
      visit admin_root_path
      assert_no_selector "[data-umami-site]", visible: :all
      assert_empty page.evaluate_script("metrics")
    end
  end
end
