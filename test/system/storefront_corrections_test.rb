require "application_system_test_case"

class StorefrontCorrectionsTest < ApplicationSystemTestCase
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

    active = find("nav a[aria-current=page]")
    normal_color = active.evaluate_script("getComputedStyle(this).color")
    active.hover
    assert_not_equal normal_color, active.evaluate_script("getComputedStyle(this).color")
    assert_equal "underline", active.evaluate_script("getComputedStyle(this).textDecorationLine")
    active.send_keys(:arrow_right)
    assert active.evaluate_script("this.matches(':focus-visible')")
    assert_equal "solid", active.evaluate_script("getComputedStyle(this).outlineStyle")
  ensure
    page.current_window.resize_to(1400, 1000)
  end

  test "homepage editorial links support keyboard navigation including the Spirathlon fragment" do
    [
      [ "Découvrez ce que contient ma spiruline", composition_path ],
      [ "Découvrez la composition de la spiruline", composition_path ],
      [ "Découvrez le Spirathlon®", composition_path(anchor: "cible-spirathlon") ]
    ].each do |label, path|
      visit root_url
      within ".svl-editorial-section" do
        find_link(label).send_keys(:enter)
      end
      assert_current_path URI.join(root_url, path).to_s, url: true
      assert_selector "#cible-spirathlon:target" if path.include?("#")
    end
  end
end
