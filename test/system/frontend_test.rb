require "application_system_test_case"

class FrontendTest < ApplicationSystemTestCase
  test "admin keeps Bootstrap presentation after navigating from the storefront" do
    visit root_url
    click_link "Connexion"
    find("#user_email").set(users(:admin).email)
    find("#user_password").set("password123")
    find("input[type=submit]").click
    assert_selector "body.svl-public"
    visit admin_root_url
    assert_selector "h1", text: "Admin dashboard"
    assert_selector "main.container.py-5"
    assert_no_selector "body.svl-public"
    assert_no_selector ".svl-header, .svl-footer"
    assert_equal "rgb(33, 37, 41)", page.evaluate_script("getComputedStyle(document.body).color")
    assert_includes page.evaluate_script("getComputedStyle(document.body).fontFamily"), "system-ui"
  end

  test "public navigation collapses on mobile and brand images load" do
    page.current_window.resize_to(390, 844)
    visit root_url
    assert_selector "body.svl-public"
    assert_equal "rgb(0, 68, 66)", page.evaluate_script('getComputedStyle(document.querySelector(".svl-header")).backgroundColor')
    assert_selector "#public-navigation", visible: :hidden
    find("button[aria-label='Afficher le menu']").click
    assert_selector "#public-navigation.show"
    assert_selector "button[aria-expanded='true']"
    within "#public-navigation" do
      click_link "Panier"
    end
    assert_selector "h1", text: "Shopping cart"
    assert_selector "#public-navigation", visible: :hidden
    find("footer").scroll_to(:bottom)
    assert_selector "footer img"
    page.document.synchronize do
      assert_equal 0, page.evaluate_script("Array.from(document.images).filter(image => !image.complete || image.naturalWidth === 0).length")
    end
    find("button[aria-label='Afficher le menu']").click
    assert_selector "#public-navigation.show"
    find("button[aria-label='Afficher le menu']").click
    assert_no_selector "#public-navigation.show"
  ensure
    page.current_window.resize_to(1400, 1000)
  end

  test "Bootstrap and Stimulus work on the public homepage" do
    visit root_url
    assert_selector "h1", text: "Source naturelle de protéines pour votre vitalité"

    # Exercise the real ES modules without adding demo controls to the homepage.
    page.execute_script <<~JS
      const fixture = document.createElement("div")
      fixture.innerHTML = '<div data-controller="hello"></div><button class="btn btn-primary" data-bs-toggle="collapse" data-bs-target="#bootstrap-check">Toggle Bootstrap</button><div id="bootstrap-check" class="collapse">Bootstrap works</div>'
      document.querySelector("main").appendChild(fixture)
    JS
    assert_selector '[data-controller="hello"]', text: "Hello World!"
    assert_equal "rgb(13, 110, 253)", page.evaluate_script('getComputedStyle(document.querySelector("button[data-bs-target=\"#bootstrap-check\"]")).backgroundColor')
    click_button "Toggle Bootstrap"
    assert_selector "#bootstrap-check.show", text: "Bootstrap works"
  end
end
