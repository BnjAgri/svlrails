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
