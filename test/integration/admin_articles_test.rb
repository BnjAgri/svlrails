require "test_helper"

class AdminArticlesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @article = Article.create!(user: users(:admin), title: "Draft article", slug: "draft-article", content: "Draft text")
  end

  test "admin can list view and create articles using Simple Form" do
    sign_in users(:admin)
    get admin_articles_path
    assert_response :success
    assert_select "a[href=?]", admin_article_path(@article), text: @article.title
    get admin_article_path(@article)
    assert_response :success
    assert_select "h1", @article.title
    assert_select "p", "Status: Draft"
    get new_admin_article_path
    assert_response :success
    assert_select "form.simple_form[action=?]", admin_articles_path do
      assert_select "input.form-control[name='article[title]']"
      assert_select "input.form-control[name='article[slug]']"
      assert_select "textarea.form-control[name='article[content]']"
      assert_select "input[name='article[published_at]'][type='datetime-local']"
    end
    assert_difference "Article.count", 1 do
      post admin_articles_path, params: { article: { title: "New article", slug: "new-article",
        content: "New text", image_url: "https://example.com/new.jpg", user_id: users(:customer).id } }
    end
    created = Article.find_by!(slug: "new-article")
    assert_redirected_to admin_article_path(created)
    assert_equal users(:admin), created.user
    assert_equal "New text", created.content
    assert_equal "https://example.com/new.jpg", created.image_url
    assert_nil created.published_at
  end

  test "admin can edit title slug content image and schedule publication" do
    sign_in users(:admin)
    get edit_admin_article_path(@article)
    assert_response :success
    assert_select "input[name='article[title]'][value=?]", @article.title
    published_at = 1.day.from_now.change(usec: 0)
    patch admin_article_path(@article), params: { article: { title: "Edited", slug: "edited-article",
      content: "Edited content", image_url: "https://example.com/edited.jpg", published_at: published_at.iso8601,
      user_id: users(:customer).id } }
    assert_redirected_to admin_article_path(@article)
    @article.reload
    assert_equal "Edited", @article.title
    assert_equal "edited-article", @article.slug
    assert_equal "Edited content", @article.content
    assert_equal "https://example.com/edited.jpg", @article.image_url
    assert_equal published_at, @article.published_at
    assert_equal users(:admin), @article.user
    get admin_article_path(@article)
    assert_select "p", "Status: Scheduled"
    get blog_article_path(slug: @article.slug)
    assert_response :not_found
  end

  test "invalid create and duplicate slug update render form errors without changing records" do
    sign_in users(:admin)
    assert_no_difference "Article.count" do
      post admin_articles_path, params: { article: { title: "", slug: "draft-article" } }
    end
    assert_response :unprocessable_entity
    assert_select ".invalid-feedback", text: /can't be blank/
    assert_select ".invalid-feedback", text: /has already been taken/
    other = Article.create!(user: users(:admin), title: "Other", slug: "other")
    original = other.attributes
    patch admin_article_path(other), params: { article: { slug: @article.slug } }
    assert_response :unprocessable_entity
    assert_select ".invalid-feedback", text: /has already been taken/
    assert_equal original, other.reload.attributes
  end

  test "admin can publish once unpublish and cancel scheduled publication" do
    sign_in users(:admin)
    freeze_time do
      patch publish_admin_article_path(@article)
      assert_redirected_to admin_article_path(@article)
      assert_equal Time.current, @article.reload.published_at
      get blog_article_path(slug: @article.slug)
      assert_response :success
      original = @article.attributes
      travel 1.hour
      patch publish_admin_article_path(@article)
      assert_equal original, @article.reload.attributes

      patch unpublish_admin_article_path(@article)
      assert_redirected_to admin_article_path(@article)
      assert_nil @article.reload.published_at
      get blog_article_path(slug: @article.slug)
      assert_response :not_found
      @article.update!(published_at: 1.day.from_now)
      patch unpublish_admin_article_path(@article)
      assert_nil @article.reload.published_at
      @article.update!(published_at: 1.day.from_now)
      patch publish_admin_article_path(@article)
      assert_equal Time.current, @article.reload.published_at
    end
  end

  test "publication buttons reflect draft scheduled and published states" do
    sign_in users(:admin)
    [ nil, 1.day.from_now, 1.day.ago ].each do |timestamp|
      @article.update!(published_at: timestamp)
      get admin_article_path(@article)
      assert_select "form[action=?]", publish_admin_article_path(@article), count: @article.published? ? 0 : 1
      assert_select "form[action=?]", unpublish_admin_article_path(@article), count: timestamp ? 1 : 0
      assert_select "a[href=?]", blog_article_path(slug: @article.slug), count: @article.published? ? 1 : 0
      assert_select "form[action=?] input[name='_method'][value='delete']", admin_article_path(@article)
    end
  end

  test "admin can delete an article" do
    sign_in users(:admin)
    assert_difference "Article.count", -1 do
      delete admin_article_path(@article)
    end
    assert_redirected_to admin_articles_path
    assert_not Article.exists?(@article.id)
  end

  test "customers cannot access any admin article action" do
    sign_in users(:customer)
    assert_admin_actions_denied(:forbidden)
  end

  test "unauthenticated visitors must sign in for every admin article action" do
    assert_admin_actions_denied(:redirect)
  end

  test "admin permission is rechecked on article requests" do
    admin = users(:admin)
    sign_in admin
    get admin_articles_path
    assert_response :success
    admin.update!(admin: false)
    patch publish_admin_article_path(@article)
    assert_response :forbidden
    assert_nil @article.reload.published_at
  end

  private

  def assert_admin_actions_denied(response_status)
    original = @article.attributes
    actions = [ [ :get, admin_articles_path ], [ :get, admin_article_path(@article) ],
      [ :get, new_admin_article_path ], [ :get, edit_admin_article_path(@article) ],
      [ :post, admin_articles_path ], [ :patch, admin_article_path(@article) ],
      [ :patch, publish_admin_article_path(@article) ], [ :patch, unpublish_admin_article_path(@article) ],
      [ :delete, admin_article_path(@article) ] ]
    assert_no_difference "Article.count" do
      actions.each do |method, path|
        public_send(method, path, params: { article: { title: "Forbidden", slug: "forbidden" } })
        assert_response response_status
        assert_redirected_to new_user_session_path if response_status == :redirect
        assert_no_match @article.title, response.body
        assert_equal original, @article.reload.attributes
      end
    end
  end
end
