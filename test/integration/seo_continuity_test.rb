require "test_helper"

class SeoContinuityTest < ActionDispatch::IntegrationTest
  CANONICAL_ORIGIN = "https://www.spiruline-ventoux-luberon.fr"

  test "exact WordPress URLs redirect in one hop to equivalent public pages" do
    %w[spiruline-paillettes-sachet-100g spiruline-comprimes-100g spirathlon-sachet-110g].each do |slug|
      Product.create!(name: slug, slug:, price_cents: 2000)
    end
    {
      "dans-les-medias" => Article::MEDIA_PATH,
      "spiruline-et-trail" => "/spiruline-et-trail/",
      "spiruline-et-cyclisme" => "/spiruline-et-cyclisme/",
      "proteines" => "/proteines-que-vous-apporte-vraiment-la-spiruline/"
    }.each do |slug, legacy_path|
      Article.create!(user: users(:admin), title: slug, slug:, legacy_path:, published_at: 1.day.ago)
    end

    redirects = {
      "/produit/spiruline-pure/" => "/boutique/spiruline-paillettes-sachet-100g/",
      "/produit/spiruline-comprimes/" => "/boutique/spiruline-comprimes-100g/",
      "/produit/spirathlon/" => "/boutique/spirathlon-sachet-110g/",
      "/categorie-produit/non-classe/" => "/boutique/",
      "/etiquette-produit/100g-de-spiruline-pure/" => "/boutique/spiruline-paillettes-sachet-100g/",
      "/etiquette-produit/100g-de-spiruline-pure-10g-dacerola-vitamine-c/" => "/boutique/spirathlon-sachet-110g/",
      "/spiruline-proteine/" => "/",
      "/?page_id=77" => "/composition/",
      "/?page_id=119" => "/comment-la-consommer/",
      "/?page_id=133" => "/ferme-local/",
      "/?page_id=162" => "/questions/",
      "/?page_id=1776" => "/blog/",
      "/?p=1782" => "/dans-les-medias/",
      "/?p=2026" => "/blog/spiruline-et-trail",
      "/?p=2037" => "/blog/spiruline-et-cyclisme",
      "/?p=2107" => "/blog/proteines",
      "/category/media/" => "/dans-les-medias/",
      "/category/alimentation/" => "/blog/proteines"
    }
    redirects.each do |old_path, new_path|
      get old_path
      assert_response :moved_permanently, old_path
      assert_redirected_to new_path
    end
    redirects.values.uniq.each do |path|
      get path
      assert_response :ok, path
    end

    get "/produit/inconnu/"
    assert_response :not_found
    get "/?p=9999"
    assert_response :ok
  end

  test "the sitemap lists only canonical public URLs on the definitive domain" do
    Product.create!(name: "Spiruline active", slug: "spiruline-active", price_cents: 2000, temporarily_unavailable: true)
    Product.create!(name: "Spiruline inactive", slug: "spiruline-inactive", price_cents: 2000, active: false)
    Stockist.create!(name: "Comptoir masqué", address: "1 rue de Test", city: "Apt", visible: false)
    admin = users(:admin)
    Article.create!(user: admin, title: "Publié", slug: "publie", published_at: 1.day.ago)
    Article.create!(user: admin, title: "Presse", slug: "presse", legacy_path: Article::MEDIA_PATH, published_at: 1.day.ago)
    Article.create!(user: admin, title: "Brouillon", slug: "brouillon")
    Article.create!(user: admin, title: "Planifié", slug: "planifie", published_at: 1.day.from_now)

    get "/wp-sitemap.xml"
    assert_response :moved_permanently
    assert_redirected_to "/sitemap.xml"
    follow_redirect!
    assert_response :ok
    assert_equal "application/xml", response.media_type
    xml = Nokogiri::XML(response.body, &:strict)
    paths = %w[/ /composition/ /comment-la-consommer/ /ferme-local/ /questions/ /boutique/ /blog/ /cgv
      /boutique/spiruline-active/ /blog/publie /dans-les-medias/]
    assert_equal paths.map { |path| CANONICAL_ORIGIN + path }.sort,
      xml.xpath("/s:urlset/s:url/s:loc", "s" => "http://www.sitemaps.org/schemas/sitemap/0.9").map(&:text).sort

    Stockist.first.update!(visible: true)
    get "/sitemap.xml"
    assert_includes response.body, "<loc>#{CANONICAL_ORIGIN}/points-de-vente/</loc>"
  end

  test "robots announces the sitemap and service pages can be crawled to read noindex" do
    get "/robots.txt"
    assert_response :ok
    assert_includes response.body.lines.map(&:strip), "Sitemap: #{CANONICAL_ORIGIN}/sitemap.xml"
    assert_no_match(/^Disallow:[ \t]*\S[^\r\n]*$/, response.body)

    get cart_path
    assert_equal "noindex", response.headers["X-Robots-Tag"]
    get new_user_session_path
    assert_select "meta[name=robots][content=noindex]", count: 1
  end
end
