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
      "Fatigue et alimentation",
      "Antioxydants et inflammation",
      "Sportifs : protéines, fer et vitamine C"
    ], css_select(".svl-editorial-card__heading").map(&:text)
    assert_equal %w[fatigue.gif douleur.gif sport.gif].map { |image| ActionController::Base.helpers.asset_path("legacy/#{image}") },
      css_select(".svl-editorial-card__image").map { |image| image["src"] }
    assert_select ".svl-editorial-card__body p", count: 6
    assert_select ".svl-editorial-card__body", text: /ne permettent pas d'affirmer qu'elle soulage les douleurs chroniques/
    assert_select ".svl-editorial-card__body", text: /les neuf acides aminés essentiels/
    assert_select ".svl-editorial-card__body", text: /100 g de ma spiruline et 10 g d’acérola pour 110 g de produit/

    destinations = [
      [ "Découvrir sa composition →", composition_path ],
      [ "Découvrir la spiruline →", composition_path ],
      [ "Découvrir le Spirathlon® →", composition_path(anchor: "cible-spirathlon") ]
    ]
    assert_select ".svl-editorial-card__caption a", count: 3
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
      assert_select "footer.svl-footer"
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

  test "admin and authentication keep the original layout" do
    sign_in users(:admin)
    [ admin_root_path, admin_orders_path, admin_articles_path, edit_user_registration_path ].each do |path|
      get path
      assert_response :success
      assert_select "main.container.py-5"
      assert_select "body.svl-public", count: 0
      assert_select "link[href*='site-']", count: 0
      assert_select "link[href*='fonts.googleapis.com']", count: 0
      assert_select "header.svl-header, footer.svl-footer", count: 0
    end
    sign_out users(:admin)
    get new_user_session_path
    assert_response :success
    assert_select "main.container.py-5"
    assert_select "body.svl-public", count: 0
  end
end
