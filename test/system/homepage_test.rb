require "application_system_test_case"

class HomepageTest < ApplicationSystemTestCase
  test "homepage adapts to desktop tablet and mobile and keeps a working guest catalogue" do
    product = Product.create!(name: "Spiruline test", slug: "spiruline-test", price_cents: 1740)
    Product.create!(name: "Produit inactif", slug: "inactive-test", price_cents: 100, active: false)

    [ 1440, 768, 390 ].each do |width|
      page.current_window.resize_to(width, 1400)
      visit root_url
      assert_selector "h1", count: 1
      assert_selector ".svl-editorial-card", count: 3
      assert_selector "#boutique h3", text: product.name
      assert_no_text "Produit inactif"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Horizontal overflow at #{width}px"

      positions = page.evaluate_script(<<~JS)
        [".svl-home-hero__introduction", ".svl-home-hero__portrait", ".svl-home-hero__products", ".svl-home-hero__packaging"].map(selector => {
          const rect = document.querySelector(selector).getBoundingClientRect();
          return {top: rect.top, bottom: rect.bottom, left: rect.left};
        })
      JS
      if width == 1440
        assert_operator positions[1]["left"], :>, positions[0]["left"]
        assert_in_delta positions[0]["top"], positions[1]["top"], 1
      else
        assert_operator positions[1]["top"], :>=, positions[0]["bottom"]
        assert_operator positions[2]["top"], :>, positions[1]["top"]
        assert_operator positions[3]["top"], :>, positions[2]["top"]
      end

      all(".svl-editorial-card").each { |card| card.scroll_to(:bottom) }
      find("footer").scroll_to(:bottom)
      page.document.synchronize do
        assert_equal 0, page.evaluate_script("Array.from(document.images).filter(image => !image.complete || image.naturalWidth === 0).length")
      end
      page.execute_script("window.scrollTo(0, 0)")
      page.save_screenshot("/tmp/svl-ticket16b-#{width}.png")

      find("a[href='#boutique']").send_keys(:enter)
      assert_selector "#boutique:target"
      assert_equal "#boutique", page.evaluate_script("location.hash")
      page.document.synchronize do
        visible = page.evaluate_script('(() => { const rect = document.querySelector("#boutique").getBoundingClientRect(); return rect.top >= 0 && rect.top < window.innerHeight; })()')
        raise Capybara::ExpectationNotMet, "Catalogue has not scrolled into view" unless visible
      end
    end

    within "#boutique" do
      assert_text "17.40"
      click_button "Ajouter au panier"
    end
    assert_selector "h1", text: "Shopping cart"
    assert_selector "#cart-product-#{product.id}", text: product.name
    assert_selector "#cart-subtotal", text: "17.40"

    product.update!(price_cents: 1850)
    visit root_url
    within "#boutique" do
      assert_text "18.50"
      assert_no_text "17.40"
    end
  ensure
    page.current_window.resize_to(1400, 1000)
  end
end
