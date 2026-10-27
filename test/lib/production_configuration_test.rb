require "test_helper"

class ProductionConfigurationTest < ActiveSupport::TestCase
  setup do
    @env = {
      "DATABASE_URL" => "postgresql://localhost/isolated_test",
      "APP_HOST" => "closed.example.test",
      "SMTP_ADDRESS" => "smtp.example.test",
      "SMTP_DOMAIN" => "example.test",
      "SMTP_USERNAME" => "private-test-user",
      "SMTP_PASSWORD" => "private-test-password"
    }
  end

  test "complete runtime settings and credential-backed mail identities are accepted" do
    assert_nil validate
  end

  test "each required setting fails with its name and no configuration values" do
    ProductionConfiguration::REQUIRED_ENV.each do |name|
      error = assert_raises(ArgumentError) { validate(env: @env.except(name)) }
      assert_includes error.message, name
      @env.each_value { |value| refute_includes error.message, value }
    end
  end

  test "blank settings fail before any connection is attempted" do
    error = assert_raises(ArgumentError) { validate(env: @env.merge("DATABASE_URL" => " ")) }
    assert_includes error.message, "DATABASE_URL"
  end

  test "both mail identities are required from environment or credentials" do
    error = assert_raises(ArgumentError) { validate(mailer_from: nil, admin_email: " ") }
    assert_includes error.message, "MAILER_FROM"
    assert_includes error.message, "ADMIN_EMAIL"
  end

  test "host rejects schemes paths ports and header injection" do
    [ "https://example.test", "example.test/path", "example.test:443", "example.test\r\nInjected: value" ].each do |host|
      error = assert_raises(ArgumentError) { validate(env: @env.merge("APP_HOST" => host)) }
      assert_includes error.message, "APP_HOST"
      refute_includes error.message, host
    end
  end

  test "database URL requires PostgreSQL without revealing credentials" do
    error = assert_raises(ArgumentError) { validate(env: @env.merge("DATABASE_URL" => "mysql://private-test-password@localhost/test")) }
    assert_includes error.message, "DATABASE_URL"
    refute_includes error.message, "private-test-password"
  end

  test "invalid SMTP ports fail instead of silently becoming zero" do
    [ "", "invalid", "0", "65536" ].each do |port|
      error = assert_raises(ArgumentError) { validate(env: @env.merge("SMTP_PORT" => port)) }
      assert_includes error.message, "SMTP_PORT"
    end
    assert_nil validate(env: @env.merge("SMTP_PORT" => "465"))
  end

  test "database pool covers web threads and queue polling and heartbeat" do
    [ { "DB_POOL" => "3" }, { "RAILS_MAX_THREADS" => "6", "DB_POOL" => "4" }, { "DB_POOL" => "invalid" } ].each do |settings|
      error = assert_raises(ArgumentError) { validate(env: @env.merge(settings)) }
      assert_includes error.message, "DB_POOL"
    end
    assert_nil validate(env: @env.merge("RAILS_MAX_THREADS" => "6", "DB_POOL" => "6"))
  end

  private

  def validate(env: @env, mailer_from: "sender@example.test", admin_email: "admin@example.test")
    ProductionConfiguration.validate!(env: env, mailer_from: mailer_from, admin_email: admin_email)
  end
end
