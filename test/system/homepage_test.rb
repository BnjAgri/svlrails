require "application_system_test_case"
require_relative "../support/umami_browser"

class HomepageTest < ApplicationSystemTestCase
  include UmamiBrowser

  test "homepage links to the shop and keeps the historic anchor and direct purchases" do
    products = YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml")).to_h do |attributes|
      product = Product.create!(attributes.merge("active" => true))
      [ product.sku, product ]
    end
    sachet = products.fetch(Product::PAILLETTES_LOT_SKU)
    tablets = products.fetch("SVL-COMP-100")

    browser = page.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 320, height: 640, deviceScaleFactor: 1, mobile: false)
    visit root_url
    assert_selector ".svl-navbar-shop", text: /Boutique/i
    assert_selector ".svl-navbar-basket", text: /Panier/i
    assert_no_selector "#public-navigation", visible: true
    assert page.evaluate_script(<<~JS)
      document.documentElement.scrollWidth <= innerWidth &&
        ['.svl-home-hero__price', '.svl-home-cta'].every(selector =>
          document.querySelector(selector).getBoundingClientRect().bottom <= innerHeight)
    JS
    browser.execute_cdp("Emulation.clearDeviceMetricsOverride")

    simulate_umami do
      visit root_url
      assert_selector ".svl-home-hero__price", text: "À partir de 17,50 € les 100 g"
      assert_link "Choisir ma spiruline", href: shop_path
      assert_selector ".svl-home-hero + #boutique + .svl-home-production + .svl-editorial-section"

      visit root_url(anchor: "boutique")
      assert_selector "#boutique:target"
      within "#boutique" do
        assert_selector ".svl-catalogue-card", count: 3
        assert_text "90 mg de vitamine C pour 5 g"
        assert_selector ".svl-shop-duration", text: "≈ 1 mois de cure", count: 3
        click_button "Ajouter les 4 sachets au panier"
      end
      assert_selector "#cart-subtotal", text: "66,00 €"
      assert_equal [ "home", "lot_4", 4 ], page.evaluate_script(<<~JS)
        (() => { const add = metrics.find(m => m.name === 'add_to_cart'); return [add.data.source, add.data.offer, add.data.quantity] })()
      JS

      visit root_url(anchor: "boutique")
      within "#shop-product-#{tablets.id}" do
        click_button "Ajouter 1 sachet"
      end
      assert_selector "#cart-subtotal", text: "88,50 €"
      assert_selector "#cart-total-home", text: "88,50 €"
    end

    sachet.update!(price_cents: 1850)
    visit root_url
    assert_selector ".svl-home-hero__price", text: "À partir de 18,50 € les 100 g"
    sachet.update!(temporarily_unavailable: true)
    visit root_url
    assert_selector ".svl-home-hero__price", text: "À partir de 22,50 € les 100 g"
  ensure
    browser&.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
