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
    get blog_path
    assert_response :success
    assert_select "h1", "Blog"
    assert_select "article", count: 1
    assert_select "a[href=?]", blog_article_path(slug: @published.slug), text: @published.title
    assert_no_match @draft.title, response.body
    assert_no_match @future.title, response.body
  end

  test "public show looks up slug and sets title author image and plain text paragraphs" do
    get blog_article_path(slug: @published.slug)
    assert_response :success
    assert_select "title", @published.title
    assert_select "h1", @published.title
    assert_select "p.text-muted", text: /By Admin/
    assert_select "img[src=?]", @published.image_url
    assert_select ".article-content p", text: "First paragraph"
    assert_select ".article-content p", text: "Second paragraph"
    assert_select "a[href=?]", blog_path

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
    get blog_path
    assert_select "article script, article img", count: 0
  end

  test "empty blog renders successfully" do
    @published.update!(published_at: nil)
    get blog_path
    assert_response :success
    assert_select "p", "No published articles yet."
  end
end
