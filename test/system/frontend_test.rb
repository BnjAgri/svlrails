require "application_system_test_case"

class FrontendTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "admin keeps Bootstrap presentation after navigating from the storefront" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
      width: 1440, height: 1000, deviceScaleFactor: 1, mobile: false)
    visit root_url
    account = find_link("Mon compte", enable_aria_label: true)
    assert_selector ".svl-navbar-basket + .svl-navbar-account"
    assert_equal "rgb(255, 255, 255)", account.evaluate_script("getComputedStyle(this).color")
    account.hover
    assert_selector "[role=tooltip]", text: "Mon compte"
    find(".navbar-brand").hover
    assert_no_selector "[role=tooltip]"
    find(".svl-navbar-basket").send_keys(:tab)
    assert_selector ".svl-navbar-account:focus-visible"
    assert_equal "solid", account.evaluate_script("getComputedStyle(this).outlineStyle")
    assert_selector "[role=tooltip]", text: "Mon compte"
    account.send_keys(:escape)
    assert_no_selector "[role=tooltip]"
    account.send_keys(:enter)
    within "#customer-account.show form[data-client-auth-form='login']" do
      fill_in "Adresse e-mail", with: users(:admin).email
      fill_in "Mot de passe", with: "password123"
      click_button "Se connecter"
    end
    assert_current_path order_history_path
    assert_selector "body.svl-public"
    visit root_url
    click_link "Mon compte", href: order_history_path, enable_aria_label: true
    assert_current_path order_history_path
    visit admin_root_url
    assert_selector "h1", text: "Tableau de bord"
    assert_selector "main.container.py-5"
    assert_no_selector "body.svl-public"
    assert_no_selector ".svl-header, .svl-footer"
    assert_equal "rgb(33, 37, 41)", page.evaluate_script("getComputedStyle(document.body).color")
    assert_includes page.evaluate_script("getComputedStyle(document.body).fontFamily"), "system-ui"
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  test "public navigation collapses on mobile and brand images load" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 1, mobile: false)
    visit root_url
    assert_selector "body.svl-public"
    assert_equal "rgb(0, 68, 66)", page.evaluate_script('getComputedStyle(document.querySelector(".svl-header")).backgroundColor')
    assert_selector "#public-navigation", visible: :hidden
    assert_link "Compte"
    assert_no_link "Mon compte", enable_aria_label: true
    click_link "Compte"
    assert_selector "#customer-account.show"
    assert_selector "#customer-account input:focus"
    find("#customer-account.show [data-bs-dismiss='modal']").click
    assert_no_selector "#customer-account.show"
    find("button[aria-label='Afficher le menu']").click
    assert_selector "#public-navigation.show"
    assert_selector ".navbar-toggler[aria-expanded='true']"
    assert_no_selector "#spiruline-navigation-toggle"
    within "#public-navigation" do
      assert_equal [composition_path, consumption_path, questions_path, farm_path, blog_path],
        all("a", count: 5).map { |link| URI(link[:href]).path }
      find_link("Des questions ?", href: questions_path).send_keys(:enter)
    end
    assert_current_path questions_path
    find(".navbar-toggler").click
    assert_selector "#public-navigation a[aria-current='page']", text: /Des questions/i
    find(".svl-navbar-basket").click
    assert_selector "h1", text: "Votre panier"
    assert_selector "#public-navigation", visible: :hidden
    assert_selector ".svl-navbar-logo"
    page.document.synchronize do
      assert_equal 0, page.evaluate_script("Array.from(document.images).filter(image => !image.complete || image.naturalWidth === 0).length")
    end
    find("button[aria-label='Afficher le menu']").click
    assert_selector "#public-navigation.show"
    find("button[aria-label='Afficher le menu']").click
    assert_no_selector "#public-navigation.show"
    sign_in users(:customer)
    visit root_url
    click_link "Compte", href: order_history_path
    assert_current_path order_history_path
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  test "Bootstrap and Stimulus work on the public homepage" do
    visit root_url
    assert_selector "h1", text: "Spiruline artisanale française, cultivée au pied du Ventoux"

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

  test "primary links and form submits use the shared button colors and alignment" do
    sign_in users(:admin)
    [
      [ commercial_checkout_path, "main a.svl-shop-button" ],
      [ admin_delivery_preview_path, "main input[type=submit].svl-shop-button" ]
    ].each do |path, selector|
      visit path
      style = find(selector).evaluate_script(<<~JS)
        ((style) => [style.color, style.backgroundColor, style.justifyContent, style.alignItems, style.textAlign])(getComputedStyle(this))
      JS
      assert_equal [ "rgb(255, 255, 255)", "rgb(0, 85, 83)", "center", "center", "center" ], style, path
    end
  end
end
