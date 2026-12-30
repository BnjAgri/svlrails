require "application_system_test_case"

class QuestionsTest < ApplicationSystemTestCase
  test "FAQ stays readable with correct illustrations and usable navigation at all widths" do
    [ 1440, 1200, 768, 390 ].each do |width|
      page.current_window.resize_to(width, 1400)
      visit questions_url
      assert_selector "h1", count: 1, text: "Questions - Réponses"
      assert_selector ".svl-questions h2", count: 7
      assert_selector ".svl-questions-answer", count: 7
      assert_no_text "Banaste"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Horizontal overflow at #{width}px"
      if width >= 1200
        centers = all("nav .nav-link").map do |link|
          link.evaluate_script("(({ top, height }) => top + height / 2)(this.getBoundingClientRect())")
        end
        centers.each { |center| assert_in_delta centers.first, center, 1, "Navbar wraps at #{width}px" }
      else
        assert_selector "#public-navigation", visible: :hidden
      end
      rows = all(".svl-questions-row")
      rows.each_with_index do |row, index|
        columns = row.all(":scope > div")
        positions = columns.map { |column| column.evaluate_script("this.getBoundingClientRect().toJSON()") }
        if width >= 992
          assert_in_delta positions[0]["top"], positions[1]["top"], 1
          leftmost = columns.zip(positions).min_by { |_, position| position["left"] }.first
          assert_equal index.even?, leftmost.has_selector?("img")
        else
          assert_operator positions[1]["top"], :>=, positions[0]["bottom"]
          assert_equal index.even?, columns.first.has_selector?("img")
        end
      end
      all("img").each do |image|
        image.execute_script("this.scrollIntoView({block: 'center'})")
        page.document.synchronize do
          raise Capybara::ExpectationNotMet, "Image has not loaded: #{image[:src]}" unless image.evaluate_script("this.complete && this.naturalWidth > 0")
        end
      end
      delivery_image = find("section[aria-labelledby=mondial-relay] img")
      assert_equal [ 600, 600 ], delivery_image.evaluate_script("[this.naturalWidth, this.naturalHeight]")
      all(".svl-questions img").each do |image|
        dimensions = image.evaluate_script("({width: this.width, height: this.height, naturalWidth: this.naturalWidth, naturalHeight: this.naturalHeight, source: this.currentSrc})")
        assert_in_delta dimensions["naturalWidth"].fdiv(dimensions["naturalHeight"]), dimensions["width"].fdiv(dimensions["height"]), 0.02
        refute_includes dimensions["source"], "compote"
      end
      if width != 1200
        page.execute_script("window.scrollTo(0, 0); document.documentElement.style.scrollbarGutter = 'stable'")
        page.driver.browser.execute_async_script("const done = arguments[0]; document.fonts.ready.then(done)")
        directory = Rails.root.join("docs/screenshots/ticket-20b")
        FileUtils.mkdir_p(directory)
        screenshot = page.driver.browser.execute_cdp("Page.captureScreenshot",
          format: "png", captureBeyondViewport: true,
          clip: { x: 0, y: 0, width: width, height: page.evaluate_script("document.documentElement.scrollHeight"), scale: 1 })
        File.binwrite(directory.join("questions-#{width}.png"), Base64.decode64(screenshot.fetch("data")))
      end
      find(".svl-questions a[href='#{composition_path}']").click
      assert_current_path composition_path
      visit questions_url
      find(".svl-questions a[href='#{farm_path}']").click
      assert_current_path farm_path
      find(".svl-composition-actions a[href='#{questions_path}']").click
      assert_current_path questions_path
      within("#question-4 + .svl-questions-answer") { click_link "la boutique de la ferme" }
      assert_current_path shop_path
      visit questions_url(anchor: "mondial-relay")
      within("section[aria-labelledby=mondial-relay]") { click_link "Voir la boutique" }
      assert_current_path shop_path
      find(".navbar-toggler").click if width < 1200
      within "nav" do
        find("#spiruline-navigation-toggle").click if width >= 1200
        click_link "Des questions ?"
      end
      assert_current_path questions_path
      visit consumption_url
      find(".svl-composition-actions a[href='#{questions_path}']").click
      assert_current_path questions_path
    end
  ensure
    page.current_window.resize_to(1400, 1000)
  end

  test "all FAQ answers are visible with page JavaScript disabled" do
    page.driver.browser.execute_cdp("Emulation.setScriptExecutionDisabled", value: true)
    visit questions_url
    assert_selector ".svl-questions h2", count: 7
    assert_selector ".svl-questions-answer", count: 7
    assert_text "En un mot, non…"
    assert_text "Duo de la Ferme"
    assert_selector ".svl-questions-contact a[href^='mailto:']"
    assert_no_text "Banaste"
  ensure
    page.driver.browser.execute_cdp("Emulation.setScriptExecutionDisabled", value: false)
  end
end
