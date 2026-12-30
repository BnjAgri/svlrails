require "application_system_test_case"

class ConsumptionTest < ApplicationSystemTestCase
  test "consumption preserves responsive imagery and working editorial and navbar destinations" do
    [ 1440, 992, 768, 390 ].each do |width|
      page.current_window.resize_to(width, 1400)
      visit consumption_url
      assert_selector "h1", count: 1, text: "Comment la consommer ?"
      assert_selector ".svl-consumption-recommendations li", count: 5
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Horizontal overflow at #{width}px"
      all("img").each do |image|
        image.execute_script("this.scrollIntoView({block: 'center'})")
        page.document.synchronize do
          raise Capybara::ExpectationNotMet, "Image has not loaded: #{image[:src]}" unless image.evaluate_script("this.complete && this.naturalWidth > 0")
        end
      end
      image = find("picture img")
      filename = width < 992 ? "spiru_conso_compote_tablet.jpg" : "spiru_conso_compote.jpg"
      assert_equal page.evaluate_script("new URL(#{ActionController::Base.helpers.asset_path("legacy/#{filename}").to_json}, location.href).href"), image.evaluate_script("this.currentSrc")
      assert_equal width < 992 ? 158 : 353, image.evaluate_script("this.naturalHeight")
      all(".svl-consumption img").each do |illustration|
        dimensions = illustration.evaluate_script("({width: this.width, height: this.height, naturalWidth: this.naturalWidth, naturalHeight: this.naturalHeight})")
        assert_in_delta dimensions["naturalWidth"].fdiv(dimensions["naturalHeight"]), dimensions["width"].fdiv(dimensions["height"]), 0.02
      end

      if width != 992
        page.execute_script("window.scrollTo(0, 0); document.documentElement.style.scrollbarGutter = 'stable'")
        page.driver.browser.execute_async_script("const done = arguments[0]; document.fonts.ready.then(done)")
        directory = Rails.root.join("docs/screenshots/ticket-18b")
        FileUtils.mkdir_p(directory)
        screenshot = page.driver.browser.execute_cdp("Page.captureScreenshot",
          format: "png", captureBeyondViewport: true,
          clip: { x: 0, y: 0, width: width, height: page.evaluate_script("document.documentElement.scrollHeight"), scale: 1 })
        File.binwrite(directory.join("consumption-#{width}.png"), Base64.decode64(screenshot.fetch("data")))
      end

      find(".svl-consumption .svl-composition-link[href='#{composition_path(anchor: "cible-spirathlon")}']").click
      assert_current_path composition_url(anchor: "cible-spirathlon"), url: true
      assert_selector "#cible-spirathlon:target"
      find(".svl-composition-actions a[href='#{consumption_path}']").click
      assert_current_path consumption_path
      find(".svl-consumption .svl-composition-order").click
      assert_current_path root_url(anchor: "boutique"), url: true
      assert_selector "#boutique:target"
      find("button[aria-label='Afficher le menu']").click if width < 1200
      within "nav" do
        find("#spiruline-navigation-toggle").click if width >= 1200
        click_link "Comment la consommer ?"
      end
      assert_current_path consumption_path
      assert_selector "footer.svl-footer"
    end
  ensure
    page.current_window.resize_to(1400, 1000)
  end
end
