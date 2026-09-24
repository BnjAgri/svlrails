require "test_helper"

class UserAuthenticationTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "registration is public and cannot grant admin access" do
    get new_user_registration_path
    assert_response :success

    assert_difference "User.count", 1 do
      post user_registration_path, params: { user: {
        email: "new@example.com", password: "password123", password_confirmation: "password123",
        first_name: "Jane", last_name: "Doe", address: "1 Main Street",
        postcode: "75001", city: "Paris", admin: true
      } }
    end
    assert_redirected_to root_path
    user = User.find_by!(email: "new@example.com")
    assert_equal [ "Jane", "Doe", "1 Main Street", "75001", "Paris" ],
      user.values_at(:first_name, :last_name, :address, :postcode, :city)
    assert_not user.admin?
    get admin_root_path
    assert_response :forbidden
  end

  test "customers can log in and log out" do
    get new_user_session_path
    assert_response :success
    post user_session_path, params: { user: { email: users(:customer).email, password: "password123" } }
    assert_redirected_to root_path
    get edit_user_registration_path
    assert_response :success
    delete destroy_user_session_path
    assert_redirected_to root_path
    get admin_root_path
    assert_redirected_to new_user_session_path
  end

  test "invalid passwords do not authenticate" do
    post user_session_path, params: { user: { email: users(:admin).email, password: "wrong-password" } }
    assert_response :unprocessable_content
    get admin_root_path
    assert_redirected_to new_user_session_path
  end

  test "account updates cannot grant admin access" do
    user = users(:customer)
    sign_in user
    put user_registration_path, params: { user: {
      first_name: "Updated", admin: true, current_password: "password123"
    } }
    assert_redirected_to root_path
    assert_equal "Updated", user.reload.first_name
    assert_not user.admin?
    get admin_root_path
    assert_response :forbidden
  end
end
