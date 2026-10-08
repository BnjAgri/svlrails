require "test_helper"

class ArticleTest < ActiveSupport::TestCase
  setup do
    @article = Article.new(user: users(:admin), title: "First article", slug: "first-article", content: "Hello")
  end

  test "title slug and author are required" do
    assert @article.valid?
    [ :title, :slug, :user ].each do |attribute|
      invalid = @article.dup
      invalid.public_send("#{attribute}=", nil)
      assert_not invalid.valid?
      assert invalid.errors[attribute].any?
    end
  end

  test "slug is normalized and unique" do
    @article.slug = " First-Article "
    @article.save!
    assert_equal "first-article", @article.slug
    duplicate = @article.dup
    duplicate.slug = "FIRST-ARTICLE"
    assert_not duplicate.valid?
    assert_includes duplicate.errors[:slug], "has already been taken"
  end

  test "database enforces slug uniqueness" do
    @article.save!
    duplicate = @article.dup
    assert_raises ActiveRecord::RecordNotUnique do
      Article.transaction(requires_new: true) { duplicate.save!(validate: false) }
    end
  end

  test "slug must fit a single readable URL segment" do
    [ "hello world", "with/slash", "<script>", "-leading", "trailing-" ].each do |slug|
      @article.slug = slug
      assert_not @article.valid?, "Expected #{slug.inspect} to be invalid"
      assert @article.errors[:slug].any?
    end
  end

  test "published scope includes past and exact current time but excludes drafts and future dates" do
    freeze_time do
      past = @article.dup.tap { |article| article.update!(slug: "past", published_at: 1.day.ago) }
      current = @article.dup.tap { |article| article.update!(slug: "current", published_at: Time.current) }
      future = @article.dup.tap { |article| article.update!(slug: "future", published_at: 1.second.from_now) }
      @article.save!
      assert_equal [ past.id, current.id ].sort, Article.published.pluck(:id).sort
      assert past.published?
      assert current.published?
      assert_not future.published?
      assert_not @article.published?
      travel 1.second
      assert_includes Article.published, future
    end
  end

  test "image URL is optional and limited to HTTP or HTTPS" do
    [ nil, "", "https://example.com/image.jpg", "http://example.com/image.jpg" ].each do |url|
      @article.image_url = url
      assert @article.valid?
    end
    @article.image_url = "javascript:alert(1)"
    assert_not @article.valid?
    assert @article.errors[:image_url].any?
  end
end
