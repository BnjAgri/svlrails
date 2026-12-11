require "test_helper"

class StockistsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "deleting a point of sale requires an administrator" do
    shop = Stockist.create!(name: "Comptoir de recette", address: "1 rue de Test 84400", city: "Apt")
    assert_no_difference "Stockist.count" do
      delete admin_stockist_path(shop)
      assert_redirected_to new_user_session_path
      sign_in users(:customer)
      delete admin_stockist_path(shop)
      assert_response :forbidden
    end
  end

  test "the public list groups visible points by commune and includes points without coordinates" do
    shop = Stockist.create!(name: "Épicerie de Pernes", address: "2 rue de Test 84210", city: "Pernes-les-Fontaines", visible: true)
    Stockist.create!(name: "Comptoir", address: "1 rue de Test 84400", city: "Apt", visible: true, website_url: "https://example.test")
    Stockist.create!(name: "Épicerie", address: "3 rue de Test 84400", city: "APT", visible: true)
    Stockist.create!(name: "Adresse privée", address: "4 rue de Test 84210", city: "Pernes-les-Fontaines")

    get stockists_path
    assert_response :success
    assert_equal "/points-de-vente/", stockists_path
    assert_select "h1", "Où trouver ma spiruline ?"
    assert_equal [ "Spiruline Ventoux Luberon — Marché de Pernes-les-Fontaines", "Apt", "Pernes-les-Fontaines",
      "Envie de proposer ma spiruline dans votre boutique ?" ], css_select("main h2").map(&:text)
    assert_equal [ "Comptoir", "Épicerie", shop.name ], css_select("main h3").map(&:text)
    assert_select "main a[href='https://example.test']", text: "Site web"
    assert_select "main a[aria-label='Itinéraire vers Épicerie de Pernes']" do |links|
      directions = URI.parse(links.first["href"])
      assert_equal "www.google.com", directions.host
      assert_equal shop.full_address, URI.decode_www_form(directions.query).to_h.fetch("destination")
    end
    assert_select "main a[href^='mailto:spirulineventoux@gmail.com?']", text: "Devenir revendeur" do |links|
      query = links.first["href"].split("?", 2).last
      assert_equal "Devenir revendeur Spiruline Ventoux Luberon", URI.decode_www_form(query).to_h.fetch("subject")
    end
    assert_select "main", text: /2 rue de Test 84210 Pernes-les-Fontaines/
    assert_no_match "Adresse privée", response.body
  end

  test "only the stockists page can render a map and a secret token stays private" do
    previous_token = ENV["MAPBOX_ACCESS_TOKEN"]
    Stockist.create!(name: "Comptoir", address: "1 rue de Test 84400", city: "Apt",
      latitude: 43.876, longitude: 5.396, visible: true)

    ENV["MAPBOX_ACCESS_TOKEN"] = "sk.secret"
    get stockists_path
    assert_response :success
    assert_select "[data-controller=stockist-map]", count: 0
    assert_no_match "sk.secret", response.body

    ENV["MAPBOX_ACCESS_TOKEN"] = "pk.recette"
    get root_path
    assert_select "[data-controller=stockist-map]", count: 0
    get stockists_path
    assert_select "[data-controller=stockist-map][hidden]"
    assert_select "main h3", text: "Comptoir"
  ensure
    ENV["MAPBOX_ACCESS_TOKEN"] = previous_token
  end

  test "both historical URLs lead to the points of sale even without a visible reseller" do
    stockist = Stockist.create!(name: "Comptoir", address: "1 rue de Test 84400", city: "Apt")
    assert_not stockist.visible?
    get stockists_path
    assert_response :success
    assert_select "section[aria-labelledby=stockist-market-heading] address", "287 quai de Verdun, 84210 Pernes-les-Fontaines"
    assert_select "section[aria-labelledby=stockist-market-heading] p", "Tous les samedis de 8 h à 12 h 30"

    [ false, true, false ].each do |visible|
      stockist.update!(visible:)
      get root_path
      assert_select "section[aria-labelledby=market-heading] a[href=?]", stockists_path,
        text: "Points de vente", count: 1

      [ Article::STOCKISTS_PATH, "/?p=2420" ].each do |path|
        get path
        assert_response :moved_permanently
        assert_redirected_to stockists_path
        follow_redirect!
        assert_response :ok
        assert_select "main h3", text: stockist.name, count: visible ? 1 : 0
      end
    end
  end

  test "a previously published reseller archive stays private and the old URL serves the current list" do
    archive = Article.create!(user: users(:admin), title: "Archive des revendeurs", slug: "2420-2", legacy_path: Article::STOCKISTS_PATH)
    archive.update_column(:published_at, 1.day.ago)
    get Article::STOCKISTS_PATH
    assert_response :moved_permanently
    assert_redirected_to stockists_path
    follow_redirect!
    assert_response :ok

    get blog_path
    assert_select "main a", text: archive.title, count: 0
    get blog_article_path(slug: archive.slug)
    assert_response :not_found
  end

  test "the old reseller article stays a draft and its Rails URL stays private" do
    admin = users(:admin)
    archive = Article.create!(user: admin, title: "Où retrouver votre spiruline préférée ?", slug: "2420-2",
      legacy_path: Article::STOCKISTS_PATH, wordpress_published_at: Time.utc(2023, 1, 16, 10, 25, 1))
    stockist = Stockist.create!(name: "Comptoir", address: "1 rue de Test 84400", city: "Apt", visible: true)
    sign_in admin

    patch publish_admin_article_path(archive)
    assert_redirected_to admin_article_path(archive)
    patch admin_article_path(archive), params: { article: { published_at: Time.current } }
    assert_response :unprocessable_entity
    assert_nil archive.reload.published_at
    assert_equal Time.utc(2023, 1, 16, 10, 25, 1), archive.wordpress_published_at

    get blog_article_path(slug: archive.slug)
    assert_response :not_found
    get blog_path
    assert_select "main a", text: archive.title, count: 0
    get stockists_path
    assert_select "main h3", text: stockist.name
  end

  test "only admins can manage points of sale and invalid coordinates and URLs are rejected" do
    params = { stockist: { name: "Comptoir", address: "1 rue de Test 84400", city: "Apt" } }
    get admin_stockists_path
    assert_redirected_to new_user_session_path
    sign_in users(:customer)
    assert_no_difference "Stockist.count" do
      post(admin_stockists_path, params:)
      assert_response :forbidden
    end

    sign_in users(:admin)
    [ { latitude: 44 }, { latitude: 91, longitude: 5 }, { latitude: "nord", longitude: 5 },
      { website_url: "javascript:alert(1)" } ].each do |fields|
      assert_no_difference "Stockist.count" do
        post admin_stockists_path, params: { stockist: params[:stockist].merge(fields) }
        assert_response :unprocessable_entity
      end
    end
  end
end
