require "test_helper"
require "securerandom"

class AdminProvisioningTest < ActiveSupport::TestCase
  setup do
    @email = "initial-owner@example.test"
    @password = SecureRandom.hex(24)
  end

  test "missing configuration explicitly skips provisioning without changing accounts" do
    with_configuration do
      output = nil
      assert_no_difference "User.count" do
        output = capture_io { load_seeds }.first
      end
      assert_includes output, "Administrator provisioning skipped"
    end
  end

  test "initial provisioning requires an email" do
    with_configuration(password: @password) do
      assert_no_difference "User.count" do
        error = assert_raises(ArgumentError) { load_seeds }
        assert_equal "INITIAL_ADMIN_EMAIL is required for administrator provisioning.", error.message
      end
    end
  end

  test "initial provisioning requires a password" do
    with_configuration(email: @email) do
      assert_no_difference "User.count" do
        error = assert_raises(ArgumentError) { load_seeds }
        assert_equal "INITIAL_ADMIN_PASSWORD is required to create the initial administrator.", error.message
      end
    end
  end

  test "initial provisioning creates an administrator and repeated seeds preserve credentials" do
    with_configuration(email: "  #{@email.upcase}  ", password: @password) do
      assert_difference "User.count", 1 do
        capture_io { load_seeds }
      end
      user = User.find_by!(email: @email)
      assert user.admin?
      assert user.valid_password?(@password)
      updated_at = user.updated_at

      assert_no_difference "User.count" do
        capture_io { load_seeds }
      end
      assert_equal updated_at, user.reload.updated_at
      assert user.valid_password?(@password)
    end
  end

  test "existing administrator ignores a different supplied password" do
    user = User.create!(email: @email, password: @password, admin: true)
    updated_at = user.updated_at
    replacement = SecureRandom.hex(24)

    with_configuration(email: @email.upcase, password: replacement) do
      capture_io { load_seeds }
    end

    assert_equal updated_at, user.reload.updated_at
    assert_equal @email, user.email
    assert user.admin?
    assert user.valid_password?(@password)
    assert_not user.valid_password?(replacement)
  end

  test "existing administrator needs no provisioning password" do
    user = User.create!(email: @email, password: @password, admin: true)
    updated_at = user.updated_at

    with_configuration(email: @email) do
      output = capture_io { load_seeds }.first
      assert_includes output, "Account already exists"
    end

    assert_equal updated_at, user.reload.updated_at
    assert user.valid_password?(@password)
    assert user.admin?
  end

  test "existing customer is never promoted or given new credentials" do
    user = User.create!(email: @email, password: @password)
    updated_at = user.updated_at

    with_configuration(email: @email, password: SecureRandom.hex(24)) do
      capture_io { load_seeds }
    end

    assert_equal updated_at, user.reload.updated_at
    assert_not user.admin?
    assert user.valid_password?(@password)
  end

  test "invalid initial credentials cannot create an account" do
    with_configuration(email: @email, password: SecureRandom.hex(1)) do
      assert_no_difference "User.count" do
        assert_raises(ActiveRecord::RecordInvalid) { load_seeds }
      end
    end
  end

  private

  def load_seeds
    load Rails.root.join("db/seeds.rb")
  end

  def with_configuration(email: nil, password: nil)
    keys = %w[INITIAL_ADMIN_EMAIL INITIAL_ADMIN_PASSWORD]
    previous = ENV.values_at(*keys)
    ENV[keys[0]] = email
    ENV[keys[1]] = password
    yield
  ensure
    keys.zip(previous).each { |key, value| ENV[key] = value }
  end
end
