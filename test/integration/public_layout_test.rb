require "test_helper"

class PublicLayoutTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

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
