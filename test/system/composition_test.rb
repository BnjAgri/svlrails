require "application_system_test_case"

class CompositionTest < ApplicationSystemTestCase
  test "composition presents the whole page and its links on desktop and mobile" do
    spirathlon = Product.create!(name: "Spirathlon®", slug: "spirathlon-sachet-110g",
      sku: Product::SPIRATHLON_SKU, price_cents: 2500, packaging_type: "Sachet", net_weight_grams: 110)

    [ [ 390, 844 ], [ 1440, 1000 ] ].each do |width, height|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
        width: width, height: height, deviceScaleFactor: 1, mobile: false)
      visit composition_url
      assert_selector "h1", count: 1, text: "La spiruline, c'est quoi ?"
      assert_selector ".svl-composition img", count: 7

      heading_positions = all(".svl-composition h2").map { |heading| heading.evaluate_script("this.offsetTop") }
      assert_equal heading_positions.sort, heading_positions
      columns = all(".svl-composition-introduction > div")
      intro, photo = columns.map { |column| column.evaluate_script("this.getBoundingClientRect().toJSON()") }
      if width == 1440
        assert_operator photo["left"], :>=, intro["right"]
        assert_operator photo["top"], :<, intro["bottom"]
      else
        assert_operator photo["top"], :>=, intro["bottom"]
      end

      charts = all(".svl-composition-chart")
      assert_equal 3, charts.size
      charts.each { |chart| assert_operator chart.evaluate_script("this.clientWidth"), :>=, 215 }
      if width == 390
        tops = charts.map { |chart| chart.evaluate_script("this.getBoundingClientRect().top") }
        assert_equal 3, tops.uniq.size
      end

      prepare_capture
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Horizontal overflow at #{width}px"
      assert_equal 0, page.evaluate_script("Array.from(document.images).filter(image => !image.complete || image.naturalWidth === 0).length")
      capture(width)

      find_link("Composition de la spiruline").send_keys(:enter)
      assert_selector "#cible-composition:target"
      within "section[aria-labelledby=production-heading]" do
        assert_link "Commander", href: shop_path
        assert_link "Découvrir la ferme", href: farm_path
        assert_link "Comment la consommer ?", href: consumption_path
      end

      within(".svl-composition-actions") { find_link("Commander").send_keys(:enter) }
      assert_current_path shop_path
      visit composition_url
      within(".svl-composition-actions") { find_link("Découvrir la ferme").send_keys(:enter) }
      assert_current_path farm_path
      visit composition_url
      within(".svl-composition-actions") { find_link("Comment la consommer ?").send_keys(:enter) }
      assert_current_path consumption_path
      find_link(href: composition_path(anchor: "cible-spirathlon")).send_keys(:enter)
      assert_current_path composition_url(anchor: "cible-spirathlon"), url: true
      assert_selector "#cible-spirathlon:target"
      within "section[aria-labelledby=cible-spirathlon]" do
        assert_text "110 g · 25 € TTC"
        find_link("Découvrir Spirathlon®").send_keys(:enter)
      end
      assert_current_path shop_product_path(slug: spirathlon.slug)

      visit root_url
      find_link("Particularités du Spirathlon →").send_keys(:enter)
      assert_current_path composition_url(anchor: "cible-spirathlon"), url: true
      assert_selector "#cible-spirathlon:target"
      assert_selector "footer.svl-footer"
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  private

  def prepare_capture
    page.execute_script("document.querySelectorAll('img[loading=lazy]').forEach(image => image.loading = 'eager')")
    page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1];
      Promise.allSettled([document.fonts.ready, ...Array.from(document.images, image => image.decode())])
        .then(() => {
          window.scrollTo({top: 0, behavior: 'instant'});
          requestAnimationFrame(() => done());
        });
    JS
  end

  def capture(width)
    directory = ENV["SVL_COMPOSITION_SCREENSHOTS"]
    return if directory.blank?

    screenshot = page.driver.browser.execute_cdp("Page.captureScreenshot",
      format: "png", captureBeyondViewport: true,
      clip: { x: 0, y: 0, width: width, height: page.evaluate_script("document.documentElement.scrollHeight"), scale: 1 })
    File.binwrite(File.join(directory, "composition-#{width}.png"), Base64.decode64(screenshot.fetch("data")))
  end
end
