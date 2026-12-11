require "test_helper"

class BlogTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    travel_to Time.zone.parse("2026-10-08 12:00:00")
    @published = Article.create!(user: users(:admin), title: "Public article", slug: "public-article",
      content: "First paragraph\n\nSecond paragraph", image_url: "https://example.com/image.jpg", published_at: 1.day.ago)
    @draft = Article.create!(user: users(:admin), title: "Private draft", slug: "private-draft")
    @future = Article.create!(user: users(:admin), title: "Scheduled article", slug: "scheduled-article", published_at: 1.day.from_now)
  end

  teardown do
    travel_back
  end

  test "public blog shows only published articles with slug links" do
    get "/blog"
    assert_response :moved_permanently
    assert_redirected_to "/blog/"

    get blog_path
    assert_response :success
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/blog/']", count: 1
    assert_select "meta[name=description][content]", count: 1
    assert_select "h1", "Blog"
    assert_select "article", count: 1
    assert_select "a[href=?]", blog_article_path(slug: @published.slug), text: @published.title
    assert_no_match @draft.title, response.body
    assert_no_match @future.title, response.body
  end

  test "public show looks up slug and sets title author image and plain text paragraphs" do
    get "/blog/public-article/"
    assert_response :moved_permanently
    assert_redirected_to "/blog/public-article"

    get blog_article_path(slug: @published.slug)
    assert_response :success
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/blog/public-article']", count: 1
    assert_select "title", @published.title
    assert_select "h1", @published.title
    assert_select "p.text-muted", text: /Par Admin/
    assert_select "img[src=?]", @published.image_url
    assert_select ".article-content p", text: "First paragraph"
    assert_select ".article-content p", text: "Second paragraph"
    assert_select "a[href=?]", blog_path
    data = JSON.parse(css_select("script[type='application/ld+json']").sole.text)
    assert_equal "BlogPosting", data["@type"]
    assert_equal css_select("h1").sole.text, data["headline"]
    assert_equal css_select("link[rel=canonical]").sole["href"], data["url"]
    assert_equal css_select("article time").sole["datetime"], data["datePublished"]
    assert_equal @published.image_url, data["image"]
    assert_equal({ "@type" => "Person", "name" => @published.user.first_name }, data["author"])
    assert_select "meta[name=description][content=?]", data["description"]

    get blog_article_path(slug: @published.id)
    assert_response :not_found
  end

  test "draft future and unknown slugs return not found even for admin" do
    [ nil, users(:admin) ].each do |user|
      sign_in user if user
      [ @draft.slug, @future.slug, "missing" ].each do |slug|
        get blog_article_path(slug: slug)
        assert_response :not_found
      end
    end
  end

  test "scheduled article becomes public when its publication time arrives" do
    travel 1.day
    get blog_article_path(slug: @future.slug)
    assert_response :success
    get blog_path
    assert_select "article", count: 2
    assert_select "article:first-of-type h2 a", @future.title
  end

  test "article title and content cannot inject HTML or scripts" do
    @published.update!(title: "<script>alert(1)</script>", content: "<script>alert(2)</script>\n\n<img src=x onerror=alert(3)>")
    get blog_article_path(slug: @published.slug)
    assert_response :success
    assert_select "h1 script", count: 0
    assert_select ".article-content script, .article-content img", count: 0
    assert_select ".article-content p", text: "<script>alert(2)</script>"
    data = JSON.parse(css_select("script[type='application/ld+json']").sole.text)
    assert_equal @published.title, data["headline"]
    get blog_path
    assert_select "article script, article img", count: 0
  end

  test "empty blog renders successfully" do
    @published.update!(published_at: nil)
    get blog_path
    assert_response :success
    assert_select "p", "Il n’y a aucun article publié."
  end

  test "WordPress import preserves the media URL, pins one publication and keeps the review queue private" do
    importer = WordpressBlogImport.new
    admin = users(:admin)
    assert_difference "Article.count", 5 do
      assert_difference "Article.published.count", 4 do
        importer.import!(admin:)
      end
    end

    media = Article.find_by!(legacy_path: Article::MEDIA_PATH)
    get blog_path
    assert_select "article:first-of-type h2 a[href=?]", Article::MEDIA_PATH, text: media.title
    assert_select "article", count: 5
    {
      "/spiruline-et-trail/" => "/?p=2026",
      "/spiruline-et-cyclisme/" => "/?p=2037"
    }.each do |legacy_path, query_path|
      article = Article.find_by!(legacy_path:)
      destination = blog_article_path(slug: article.slug)
      assert_equal article.wordpress_published_at, article.published_at
      get blog_path
      assert_select "article h2 a[href=?]", destination, text: article.title
      assert_select "article time[datetime=?]", article.published_at.iso8601, text: "31/12/2021"

      [ legacy_path, query_path ].each do |entry|
        get entry
        assert_response :moved_permanently
        assert_redirected_to destination
        follow_redirect!
        assert_response :ok
        assert_select "article h1", text: article.title
        assert_select ".article-content h2", text: (legacy_path.include?("trail") ?
          "Augmenter le rythme sans puiser dans les réserves" : "L’apport en fer est primordial")
        assert_select "article img[src=?]", article.image_url
        assert_select "article > p time", text: "31/12/2021"
      end
    end

    get Article::MEDIA_PATH
    assert_response :success
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/dans-les-medias/']", count: 1
    assert_select "article > p time", text: "07/12/2021"
    assert_select "img[src=?]", media.image_url
    assert_select ".article-content h2", count: 3
    assert_select ".article-content a[href^='https://']", count: 3
    assert_equal %w[2017-08-12 2015-10-10 2019-08-13], css_select(".article-content time").map { |node| node["datetime"] }
    data = JSON.parse(css_select("script[type='application/ld+json']").sole.text)
    assert_equal({ "@type" => "Organization", "name" => "Spiruline Ventoux Luberon" }, data["author"])
    assert_equal "https://www.spiruline-ventoux-luberon.fr#{media.image_url}", data["image"]
    assert_select "meta[name=description][content=?]", data["description"]
    get blog_article_path(slug: media.slug)
    assert_redirected_to Article::MEDIA_PATH
    assert_response :moved_permanently

    review = Article.find_by!(legacy_path: "/proteines-que-vous-apporte-vraiment-la-spiruline/")
    destination = blog_article_path(slug: review.slug)
    assert_equal Time.utc(2022, 1, 21, 15, 50, 40), review.published_at
    get blog_path
    assert_select "article h2 a[href=?]", destination, text: review.title
    [ review.legacy_path, "/?p=2107", "/category/alimentation/" ].each do |path|
      get path
      assert_response :moved_permanently
      assert_redirected_to destination
      follow_redirect!
      assert_response :ok
      assert_select "article h1", text: review.title
      assert_select "article img[src=?]", review.image_url
      assert_select "article > p time", text: "21/01/2022"
    end

    sign_in admin
    patch unpublish_admin_article_path(review)
    [ review.legacy_path, blog_article_path(slug: review.slug), "/?p=2107", "/category/alimentation/" ].each do |path|
      get path
      assert_response :not_found
    end

    patch admin_article_path(media), params: { article: {
      slug: "reportages-sur-la-ferme", content: '<p><a href="javascript:alert(1)" onclick="alert(2)">Archive</a></p>'
    } }
    assert_redirected_to admin_article_path(media)
    assert_no_difference "Article.count" do
      importer.import!(admin:)
    end
    get Article::MEDIA_PATH
    assert_select ".article-content a", text: "Archive"
    assert_select ".article-content a[href], .article-content [onclick]", count: 0

    patch publish_admin_article_path(review)
    assert_equal review.wordpress_published_at, review.reload.published_at
    get review.legacy_path
    assert_redirected_to blog_article_path(slug: review.slug)
    assert_response :moved_permanently
  end
end
