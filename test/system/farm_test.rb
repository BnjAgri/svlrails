require "application_system_test_case"

class FarmTest < ApplicationSystemTestCase
  test "farm keeps column order photos video proportions and usable public navigation" do
    [ 1440, 1200, 992, 768, 390 ].each do |width|
      page.current_window.resize_to(width, 1400)
      visit farm_url
      assert_selector "h1", count: 1, text: "Ma ferme : quinze ans de culture, d’innovation et de rigueur"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Horizontal overflow at #{width}px"
      if width >= 1200
        assert_no_selector ".navbar-toggler"
        centers = all("nav .nav-link").map do |link|
          link.evaluate_script("(({ top, height }) => top + height / 2)(this.getBoundingClientRect())")
        end
        centers.each { |center| assert_in_delta centers.first, center, 1, "Navbar wraps at #{width}px" }
      else
        assert_selector ".navbar-toggler"
        assert_selector "#public-navigation", visible: :hidden
      end
      positions = all(".svl-farm-columns > section").map { |column| column.evaluate_script("this.getBoundingClientRect().toJSON()") }
      assert_equal 3, positions.size
      positions.each_cons(2) do |left, right|
        if width >= 992
          assert_in_delta left["top"], right["top"], 1
          assert_operator right["left"], :>, left["left"]
        else
          assert_operator right["top"], :>=, left["bottom"]
        end
      end
      all("img").each do |image|
        image.execute_script("this.scrollIntoView({block: 'center'})")
        page.document.synchronize do
          raise Capybara::ExpectationNotMet, "Image has not loaded: #{image[:src]}" unless image.evaluate_script("this.complete && this.naturalWidth > 0")
        end
      end
      all(".svl-farm img").each do |image|
        dimensions = image.evaluate_script("({width: this.width, height: this.height, naturalWidth: this.naturalWidth, naturalHeight: this.naturalHeight})")
        assert_in_delta dimensions["naturalWidth"].fdiv(dimensions["naturalHeight"]), dimensions["width"].fdiv(dimensions["height"]), 0.02
      end
      video = find(".svl-farm iframe")
      assert_equal "https://www.youtube.com/embed/Qna81rSlvPQ", video[:src]
      dimensions = video.evaluate_script("this.getBoundingClientRect().toJSON()")
      assert_in_delta 16.0 / 9, dimensions["width"].fdiv(dimensions["height"]), 0.02
      assert_selector "a[href='https://www.youtube.com/watch?v=Qna81rSlvPQ']"

      directory = ENV["SVL_FARM_SCREENSHOTS"]
      if directory.present? && [ 1440, 768, 390 ].include?(width)
        # Give the lazy external frame a chance to load for a requested capture.
        page.driver.browser.execute_async_script(<<~JS)
          const done = arguments[0];
          const frame = document.querySelector(".svl-farm iframe");
          const finish = () => { clearTimeout(timer); frame.removeEventListener("load", finish); done(); };
          const timer = setTimeout(finish, 3000);
          frame.addEventListener("load", finish, {once: true});
          frame.scrollIntoView({block: "center"});
        JS
        page.execute_script("window.scrollTo(0, 0); document.documentElement.style.scrollbarGutter = 'stable'")
        page.driver.browser.execute_async_script("const done = arguments[0]; document.fonts.ready.then(done)")
        FileUtils.mkdir_p(directory)
        screenshot = page.driver.browser.execute_cdp("Page.captureScreenshot",
          format: "png", captureBeyondViewport: true,
          clip: { x: 0, y: 0, width: width, height: page.evaluate_script("document.documentElement.scrollHeight"), scale: 1 })
        File.binwrite(File.join(directory, "farm-#{width}.png"), Base64.decode64(screenshot.fetch("data")))
      end

      find(".svl-farm a[href='#{blog_path}']").click
      assert_current_path blog_path
      visit composition_url
      find(".svl-composition-actions a[href='#{farm_path}']").click
      assert_current_path farm_path
      find(".svl-farm .svl-composition-order").click
      assert_current_path root_url(anchor: "boutique"), url: true
      assert_selector "#boutique:target"
      if width < 1200
        find(".navbar-toggler").click
        assert_selector "#public-navigation.show"
      end
      within "#public-navigation" do
        find_link("Ma ferme", href: farm_path).execute_script("this.click()")
      end
      assert_current_path farm_path
      assert_selector "footer.svl-footer"
    end
  ensure
    page.current_window.resize_to(1400, 1000)
  end
end
