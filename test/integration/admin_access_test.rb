require "test_helper"

class AdminAccessTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "visitors can access the public homepage" do
    get root_path
    assert_response :success
  end

  test "visitors must sign in before accessing admin" do
    get admin_root_path
    assert_redirected_to new_user_session_path
    follow_redirect!
    assert_response :success
  end

  test "customers cannot access admin" do
    sign_in users(:customer)
    get admin_root_path
    assert_response :forbidden
    assert_no_match "Tableau de bord", response.body
  end

  test "admins can access the dashboard" do
    sign_in users(:admin)
    get admin_root_path
    assert_response :success
    assert_select "h1", "Tableau de bord"
    assert_select 'a.btn.btn-primary[href="https://cloud.umami.is/login"][target="_blank"][rel="noopener noreferrer"]', text: "Statistiques", count: 1
  end

  test "unconfirmed administrators cannot access the dashboard, newsletter export or Sendcloud" do
    admin = users(:admin)
    admin.update!(confirmed_at: nil)
    sign_in admin

    [ admin_root_path, admin_newsletter_subscriptions_path, export_admin_newsletter_subscriptions_path ].each do |path|
      get path
      assert_response :forbidden
    end
    post transmit_to_sendcloud_admin_order_path(orders(:guest))
    assert_response :forbidden

    admin.update!(confirmed_at: Time.current)
    get admin_root_path
    assert_response :success
  end

  test "admin permission is checked on every request" do
    user = users(:admin)
    sign_in user
    get admin_root_path
    assert_response :success

    user.update!(admin: false)
    get admin_root_path
    assert_response :forbidden
  end
end
