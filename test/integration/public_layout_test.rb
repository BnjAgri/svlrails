require "test_helper"

class PublicLayoutTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "homepage has factual metadata and working editorial destinations" do
    get root_path
    assert_response :success
    assert_select "link[rel=canonical]", count: 1
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/']", count: 1
    assert_select "meta[name=description]", count: 1
    assert_select "meta[name=description][content=?]", "Spiruline Ventoux Luberon : production artisanale de spiruline à Pernes-les-Fontaines et vente directe au marché."

    assert_equal [
      "Pour lutter contre les fatigues et les carences",
      "Pour les douleurs chroniques",
      "Pour les sportifs"
    ], css_select(".svl-editorial-card__heading").map(&:text)
    assert_equal %w[fatigue.gif douleur.gif sport.gif].map { |image| ActionController::Base.helpers.asset_path("legacy/#{image}") },
      css_select(".svl-editorial-card__image").map { |image| image["src"] }
    assert_select "main h1", text: "Spiruline artisanale française, cultivée au pied du Ventoux", count: 1
    assert_select "h1 + .svl-home-hero__tagline", text: "De ma ferme à chez vous, sans intermédiaire."
    assert_select ".svl-home-hero__description", text: /Depuis quinze ans.*Pernes-les-Fontaines/
    assert_select ".svl-home-cta[href=?]", shop_path, text: "Choisir ma spiruline"
    assert_select ".svl-home-hero__farm[href=?]", farm_path, text: "Découvrir ma ferme"
    assert_select ".svl-home-hero + #boutique + .svl-home-production + .svl-editorial-section"
    assert_select ".svl-editorial-card__body p", count: 5

    destinations = [
      [ "Découvrir sa composition →", composition_path ],
      [ "Découvrir la spiruline →", composition_path ],
      [ "Particularités du Spirathlon →", composition_path(anchor: "cible-spirathlon") ]
    ]
    assert_select ".svl-editorial-card .svl-editorial-card__caption a", count: 3
    destinations.each do |label, path|
      assert_select ".svl-editorial-card__caption a[href=?]", path, text: label
    end
    destinations.each do |_label, path|
      get path.split("#").first
      assert_response :success
      assert_select "#cible-spirathlon", count: 1 if path.include?("#")
    end
  end

  test "storefront pages use the public layout and serve brand assets" do
    [ root_path, blog_path, cart_path ].each do |path|
      get path
      assert_response :success
      assert_select "body.svl-public"
      assert_select "main#main-content:not(.container)"
      assert_select "nav[aria-label='Navigation principale'] a[href=?]", cart_path
      assert_select "nav a[aria-label*='Accueil'][href=?]", root_path
      assert_select "nav .svl-navbar-basket + a[aria-label='Mon compte'][data-account-open=orders][href=?]",
        new_user_session_path(account_destination: "orders")
      assert_select "nav a[data-account-open=orders]", "Compte"
      assert_select "footer.svl-footer" do
        assert_select "img", count: 0
        assert_select "address", text: /287 quai de Verdun, 84210 Pernes-les-Fontaines/
        assert_select "a[href=?]", stockists_path, text: "Points de vente"
        assert_select "a[href^='/users']", count: 0
        assert_select "a[href=?]", terms_path, text: "CGV et rétractation", count: 1
        assert_select "a[href=?]", withdrawal_path, count: 0
        assert_select "a[href=?]", "mailto:spirulineventoux@gmail.com"
        assert_select ".svl-footer-credit a[href='https://silicon-vallis.fr/']", text: "Silicon Vallis"
      end
    end

    get root_path
    assets = css_select("link[rel=stylesheet][href^='/assets/'], img[src^='/assets/']").map { |node| node["href"] || node["src"] }
    assets.each do |path|
      get path
      assert_response :success
    end
    %w[logo_home.png Logo_footer.png Home_Benjamin-110.jpg Packaging12-228x185-1.png fatigue.gif douleur.gif sport.gif].each do |filename|
      get ActionController::Base.helpers.asset_path("legacy/#{filename}")
      assert_response :success
    end
  end

  test "admin keeps the original layout and authentication uses the storefront" do
    sign_in users(:admin)
    [ admin_root_path, admin_orders_path, admin_articles_path ].each do |path|
      get path
      assert_response :success
      assert_select "main.container.py-5"
      assert_select "body.svl-public", count: 0
      assert_select "link[href*='site-']", count: 0
      assert_select "link[href*='fonts.googleapis.com']", count: 0
      assert_select "header.svl-header, footer.svl-footer", count: 0
    end
    get edit_user_registration_path
    assert_response :success
    assert_select ".svl-account-card h1", "Mes coordonnées"
    sign_out users(:admin)
    [ new_user_session_path, new_user_registration_path, new_user_password_path, new_user_confirmation_path ].each do |path|
      get path
      assert_response :success
      assert_select "body.svl-public main .svl-account-card"
    end
  end
end
