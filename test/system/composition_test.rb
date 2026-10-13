require "application_system_test_case"

class CompositionTest < ApplicationSystemTestCase
  test "composition renders at desktop tablet and mobile widths with working navigation and anchors" do
    [ 1440, 768, 390 ].each do |width|
      page.current_window.resize_to(width, 1400)
      visit composition_url
      assert_selector "h1", count: 1, text: "La spiruline, c'est quoi ?"
      assert_selector ".svl-composition img", count: 5
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Horizontal overflow at #{width}px"

      columns = all(".svl-composition-introduction > section")
      positions = columns.map { |column| column.evaluate_script("this.getBoundingClientRect().toJSON()") }
      if width == 1440
        assert_in_delta positions[0]["top"], positions[1]["top"], 1
        assert_operator positions[1]["left"], :>, positions[0]["left"]
      else
        assert_operator positions[1]["top"], :>=, positions[0]["bottom"]
      end

      all("img").each do |image|
        image.execute_script("this.scrollIntoView({block: 'center'})")
        page.document.synchronize do
          raise Capybara::ExpectationNotMet, "Image has not loaded: #{image[:src]}" unless image.evaluate_script("this.complete && this.naturalWidth > 0")
        end
      end
      all(".svl-composition img").each do |image|
        dimensions = image.evaluate_script("({width: this.width, height: this.height, naturalWidth: this.naturalWidth, naturalHeight: this.naturalHeight})")
        assert_in_delta dimensions["naturalWidth"].fdiv(dimensions["naturalHeight"]), dimensions["width"].fdiv(dimensions["height"]), 0.02
      end

      page.execute_script("window.scrollTo(0, 0); document.documentElement.style.scrollbarGutter = 'stable'")
      page.driver.browser.execute_async_script("const done = arguments[0]; document.fonts.ready.then(done)")
      screenshot_directory = Rails.root.join("docs/screenshots/ticket-17b")
      FileUtils.mkdir_p(screenshot_directory)
      screenshot = page.driver.browser.execute_cdp("Page.captureScreenshot",
        format: "png", captureBeyondViewport: true,
        clip: { x: 0, y: 0, width: width, height: page.evaluate_script("document.documentElement.scrollHeight"), scale: 1 })
      File.binwrite(screenshot_directory.join("composition-#{width}.png"), Base64.decode64(screenshot.fetch("data")))

      find(".svl-composition-link[href='#cible-composition']").send_keys(:enter)
      assert_selector "#cible-composition:target"
      assert_equal "#cible-composition", page.evaluate_script("location.hash")
      find(".svl-composition-order").click
      assert_current_path root_url(anchor: "boutique"), url: true, ignore_query: true
      assert_selector "#boutique:target"
      find("button[aria-label='Afficher le menu']").click if width < 992
      within "nav" do
        click_link "C'est quoi ?"
      end
      assert_current_path composition_path
      assert_selector "footer.svl-footer"
    end
  ensure
    page.current_window.resize_to(1400, 1000)
  end
end
