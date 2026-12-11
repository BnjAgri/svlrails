require "application_system_test_case"

class HomepageTest < ApplicationSystemTestCase
  test "homepage adapts to desktop tablet and mobile and keeps a working guest catalogue" do
    product = Product.create!(name: "Spiruline test", slug: "spiruline-test", price_cents: 1740)
    Product.create!(name: "Spiruline en paillettes", slug: "pot-de-spiruline", sku: "SVL-PAIL-P250", price_cents: 3950, packaging_type: "Pot", net_weight_grams: 250)
    Product.create!(name: "Spiruline en paillettes", slug: "sachet-de-spiruline", sku: "SVL-PAIL-S100", price_cents: 1750, packaging_type: "Sachet", net_weight_grams: 100)
    Product.create!(name: "Spiruline en comprimés", slug: "spiruline-comprimes", sku: "SVL-COMP-100", price_cents: 2250, packaging_type: "Sachet", net_weight_grams: 100)
    Product.create!(name: "Spirathlon®", slug: "spirathlon", sku: "SVL-SPIRATHLON-110", price_cents: 2500, packaging_type: "Sachet", net_weight_grams: 110)
    Product.create!(name: "Produit inactif", slug: "inactive-test", price_cents: 100, active: false)

    [ 1440, 768, 390 ].each do |width|
      page.current_window.resize_to(width, width == 390 ? 844 : 900)
      visit root_url
      assert_selector "h1", count: 1
      assert_selector ".svl-editorial-card", count: 3
      assert_selector "#boutique h3", text: product.name
      assert_no_text "Produit inactif"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Horizontal overflow at #{width}px"

      positions = page.evaluate_script(<<~JS)
        [".svl-home-hero h1", ".svl-home-hero__portrait", ".svl-home-hero__introduction"].map(selector => {
          const rect = document.querySelector(selector).getBoundingClientRect();
          return {top: rect.top, bottom: rect.bottom, left: rect.left};
        })
      JS
      assert_operator positions[1]["left"], :>, positions[0]["left"]
      assert_operator positions[1]["top"], :>=, positions[0]["top"]
      assert_operator positions[1]["bottom"], :<=, positions[2]["top"] if width == 390

      cta = find(".svl-home-cta[href='#boutique']")
      assert_operator cta.evaluate_script("this.getBoundingClientRect().bottom"), :<=, page.evaluate_script("window.innerHeight")
      assert_selector ".svl-editorial-section + #boutique"
      assert_selector "#boutique .svl-product-card .svl-catalogue-image img", count: 4
      [
        [ "pot-de-spiruline", "Paillettes 250 g", "Pot rigide" ],
        [ "sachet-de-spiruline", "Paillettes 100 g", "Sachet souple" ],
        [ "spiruline-comprimes", "Comprimés 100 g", "Sachet" ],
        [ "spirathlon", "Spirathlon® 110 g", "Spiruline et acérola" ]
      ].each do |slug, title, format|
        product_path = shop_product_path(slug: slug)
        within(".svl-product-card:has(h3 a[href='#{product_path}'])") do
          assert_link title, href: product_path, exact: true
          assert_selector ".svl-product-card__format", exact_text: format
        end
      end
      within ".svl-home-duo" do
        assert_text "Le pack malin"
        assert_text "2 pots de spiruline en paillettes de 250 g"
        assert_text "79,00 € TTC"
        assert_text "Livraison offerte en Point Relais"
        assert_link "Voir le Duo →", href: shop_path(anchor: "duo-de-la-ferme")
      end

      all("img[loading='lazy']").each do |image|
        image.execute_script("this.scrollIntoView({block: 'center'})")
        page.document.synchronize do
          raise Capybara::ExpectationNotMet, "Image has not loaded: #{image[:src]}" unless image.evaluate_script("this.complete && this.naturalWidth > 0")
        end
      end
      page.document.synchronize do
        loaded = page.evaluate_script("Array.from(document.images).every(image => image.complete && image.naturalWidth > 0)")
        raise Capybara::ExpectationNotMet, "Homepage images have not loaded" unless loaded
      end
      assert_equal 0, page.evaluate_script("Array.from(document.images).filter(image => !image.complete || image.naturalWidth === 0).length")
      assert_equal width, page.evaluate_script("window.innerWidth")
      page.execute_script("window.scrollTo(0, 0)")
      # Keep the content width stable when Chrome expands the screenshot viewport.
      page.execute_script("document.documentElement.style.scrollbarGutter = 'stable'")
      screenshot_directory = Rails.root.join("docs/screenshots/ticket-20g")
      FileUtils.mkdir_p(screenshot_directory)
      page.driver.browser.execute_async_script("const done = arguments[0]; document.fonts.ready.then(done)")
      card_heights = all(".svl-editorial-card").map { |card| card.evaluate_script("this.getBoundingClientRect().height").round(1) }
      puts "Editorial card heights at #{width}px (fatigue, inflammation, sport): #{card_heights.join(', ')}"
      screenshot = page.driver.browser.execute_cdp("Page.captureScreenshot",
        format: "png", captureBeyondViewport: true,
        clip: { x: 0, y: 0, width: width, height: page.evaluate_script("document.documentElement.scrollHeight"), scale: 1 })
      File.binwrite(screenshot_directory.join("homepage-#{width}.png"), Base64.decode64(screenshot.fetch("data")))

      cta.send_keys(:enter)
      assert_current_path root_path
      assert_equal "#boutique", page.evaluate_script("location.hash")
      within(".svl-home-duo") { click_link "Voir le Duo →" }
      assert_current_path shop_path
      assert_selector "#duo-de-la-ferme", text: "Le Duo de la ferme"
      assert_equal "#duo-de-la-ferme", page.evaluate_script("location.hash")
      visit root_url(anchor: "boutique")
    end

    within "#boutique" do
      assert_text "17,40"
      find("form:has(input[name='product_id'][value='#{product.id}'])").click_button "Ajouter au panier"
    end
    assert_selector "h1", text: "Votre panier"
    assert_selector "#cart-product-#{product.id}", text: product.name
    assert_selector "#cart-subtotal", text: "17,40 €"

    product.update!(price_cents: 1850)
    visit root_url
    within "#boutique" do
      assert_text "18,50"
      assert_no_text "17,40"
    end
  ensure
    page.current_window.resize_to(1400, 1000)
  end
end
