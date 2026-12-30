require "application_system_test_case"
require_relative "../support/umami_browser"

class StorefrontCorrectionsTest < ApplicationSystemTestCase
  include UmamiBrowser
  setup do
    @products = YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml")).to_h do |attributes|
      product = Product.create!(attributes.merge("active" => true))
      [ product.sku, product ]
    end
    @spirathlon = @products.fetch(Product::SPIRATHLON_SKU)
  end

  test "homepage navigation has sufficient contrast and no responsive overflow" do
    [ 320, 390, 768, 1199, 1200, 1440 ].each do |width|
      page.current_window.resize_to(width, 1000)
      visit root_url
      assert_selector ".svl-editorial-card__caption a", count: 3
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Horizontal overflow at #{width}px"
      if width < 1200
        find(".navbar-toggler").click
        assert_selector "#public-navigation.show"
        assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Expanded navigation overflow at #{width}px"
      end

      visit composition_url
      contrast = page.evaluate_script(<<~'JS')
        (() => {
          const luminance = color => {
            const channels = color.match(/\d+/g).slice(0, 3).map(value => {
              const channel = Number(value) / 255;
              return channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
            });
            return channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722;
          };
          const foreground = luminance(getComputedStyle(document.querySelector("nav .nav-link.active")).color);
          const background = luminance(getComputedStyle(document.querySelector(".svl-header")).backgroundColor);
          return (Math.max(foreground, background) + 0.05) / (Math.min(foreground, background) + 0.05);
        })()
      JS
      assert_operator contrast, :>=, 5.0, "Active navigation contrast at #{width}px: #{contrast}"
    end

    active = find("#spiruline-navigation-toggle.active")
    normal_color = active.evaluate_script("getComputedStyle(this).color")
    active.hover
    assert_not_equal normal_color, active.evaluate_script("getComputedStyle(this).color")
    assert_equal "underline", active.evaluate_script("getComputedStyle(this).textDecorationLine")
    active.send_keys(:arrow_right)
    assert active.evaluate_script("this.matches(':focus-visible')")
    assert_equal "solid", active.evaluate_script("getComputedStyle(this).outlineStyle")
    active.send_keys(:arrow_down)
    assert_selector "#spiruline-navigation.show a[href='#{composition_path}'][aria-current='page']:focus"
    find("#spiruline-navigation a:focus").send_keys(:escape)
    assert_selector "#spiruline-navigation-toggle[aria-expanded='false']:focus"
  ensure
    page.current_window.resize_to(1400, 1000)
  end

  test "homepage editorial links support keyboard navigation to composition and the Spirathlon section" do
    [
      [ "Découvrir sa composition →", composition_path ],
      [ "Découvrir la spiruline →", composition_path ],
      [ "Particularités du Spirathlon →", composition_path(anchor: "cible-spirathlon") ]
    ].each do |label, path|
      visit root_url
      within ".svl-editorial-section" do
        find_link(label).send_keys(:enter)
      end
      assert_current_path URI.join(root_url, path).to_s, url: true
      assert_selector "#cible-spirathlon:target" if path.include?("#")
    end
  end

  test "Spirathlon presentation and purchase work on mobile and desktop" do
    [ [ 390, 844 ], [ 1440, 1000 ] ].each do |width, height|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
        width: width, height: height, deviceScaleFactor: 1, mobile: false)
      product_path = shop_product_path(slug: @spirathlon.slug)
      visit root_url
      sports_card = find(".svl-editorial-card", text: "Pour les sportifs")
      capture(sports_card, "accueil", width)
      sports_card.click_link "Particularités du Spirathlon →"
      assert_current_path composition_path
      assert_selector "#cible-spirathlon:target"

      visit composition_url
      composition_card = find("section[aria-labelledby=cible-spirathlon]")
      assert composition_card.has_text?("110 g · 25 € TTC")
      capture(composition_card, "composition", width)
      composition_card.click_link "Découvrir Spirathlon®"
      assert_current_path product_path

      visit shop_url
      shop_card = find("#shop-product-#{@spirathlon.id}")
      assert shop_card.has_text?("Ma spiruline associée à l’acérola.")
      assert shop_card.has_text?("90 mg de vitamine C pour 5 g")
      assert shop_card.has_text?("25 € TTC")
      assert_selector ".svl-catalogue-card", count: 4
      capture(shop_card, "boutique", width)
      shop_card.click_button "Ajouter 1 sachet"
      assert_current_path cart_path
      assert_field "quantity-#{@spirathlon.id}", with: "1"
      assert_selector "#cart-subtotal", exact_text: "25,00 €"
      click_button "Vider le panier"
      assert_text "Votre panier est vide."
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  test "every shop offer adds the advertised quantity and keeps its analytics attribution" do
    sachet = @products.fetch(Product::PAILLETTES_LOT_SKU)
    pot = @products.fetch("SVL-PAIL-P250")
    comprimes = @products.fetch("SVL-COMP-100")
    simulate_umami do
      [
        [ "shop-product-#{sachet.id}", sachet, 1, "17,50 €", nil ],
        [ "shop-product-#{comprimes.id}", comprimes, 1, "22,50 €", nil ],
        [ "shop-product-#{@spirathlon.id}", @spirathlon, 1, "25,00 €", nil ],
        [ "shop-product-#{pot.id}", pot, 1, "39,50 €", nil ],
        [ "format-quatre-sachets", sachet, 4, "66,00 €", "lot_4" ],
        [ "duo-de-la-ferme", pot, 2, "79,00 €", "duo" ],
        [ "lot-dix-sachets", sachet, 10, "150,00 €", "lot_10" ]
      ].each do |section, product, quantity, total, offer|
        visit shop_url(anchor: section)
        assert_selector "##{section}:target"
        within("##{section}") { find(:button, text: /Ajouter/).click }
        assert_current_path cart_path
        assert_field "quantity-#{product.id}", with: quantity.to_s
        assert_selector "#cart-subtotal", exact_text: total
        assert_equal [ "view_shop", "add_to_cart", "view_cart" ], page.evaluate_script("metrics.flatMap(m => m.name || [])")
        assert_equal [ product.sku, quantity, "shop", offer ], page.evaluate_script(<<~JS)
          ['product', 'quantity', 'source', 'offer'].map(key => metrics.find(m => m.name === 'add_to_cart').data[key] ?? null)
        JS
        click_button "Vider le panier"
        assert_text "Votre panier est vide."
      end
    end
  end

  test "historic shop fragments and the new pot link resolve to their sections" do
    %w[produits-unite formats-paillettes].each do |fragment|
      visit shop_url(anchor: fragment)
      assert_selector "##{fragment}:target"
    end
    visit shop_url
    find_link(href: "#pot-250-g").click
    assert_selector "#pot-250-g:target", text: "Pot de spiruline en paillettes"
  end

  private

  def capture(element, section, width)
    directory = ENV["SVL_SPIRATHLON_SCREENSHOTS"]
    return if directory.blank?

    element.execute_script("this.scrollIntoView({block: 'center', behavior: 'instant'})")
    element.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1];
      Promise.allSettled([document.fonts.ready, ...Array.from(this.querySelectorAll("img"), image => image.decode())])
        .then(() => {
          this.scrollIntoView({block: "center", behavior: "instant"});
          requestAnimationFrame(() => done());
        });
    JS
    page.save_screenshot(File.join(directory, "#{section}-#{width}.png"))
  end
end
