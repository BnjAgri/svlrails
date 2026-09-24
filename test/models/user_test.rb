require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "users are not admins by default" do
    user = User.create!(email: "new@example.com", password: "password123")
    assert_equal false, user.reload.admin
  end

  test "email is required and unique regardless of case" do
    user = User.new(password: "password123")
    assert_not user.valid?
    assert_includes user.errors[:email], "can't be blank"

    user.email = users(:customer).email.upcase
    assert_not user.valid?
    assert_includes user.errors[:email], "has already been taken"
  end

  test "database rejects duplicate emails even when validations are bypassed" do
    assert_raises ActiveRecord::RecordNotUnique do
      User.transaction(requires_new: true) do
        users(:admin).update_columns(email: users(:customer).email.upcase)
      end
    end
  end
end
