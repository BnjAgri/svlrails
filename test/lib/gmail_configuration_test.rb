require "test_helper"
require "open3"

class GmailConfigurationTest < ActiveSupport::TestCase
  setup do
    # Transport-only placeholder; never a Google credential or SMTP connection.
    @env = ProductionConfiguration.gmail_environment(env: {
      "APP_HOST" => "closed.example.test", "DATABASE_URL" => "postgresql://localhost/isolated_test",
      "SMTP_PASSWORD" => "unused-test-value"
    })
  end

  test "Gmail defaults use the owner address and require verified STARTTLS" do
    settings = settings_for(@env)
    assert_equal "smtp.gmail.com", settings[:address]
    assert_equal 587, settings[:port]
    assert_equal "closed.example.test", settings[:domain]
    assert_equal "plain", settings[:authentication]
    %w[SMTP_USERNAME MAILER_FROM ADMIN_EMAIL].each { |key| assert_equal "spirulineventoux@gmail.com", @env[key] }
    transport = OrderSmtpDelivery.new(settings)
    assert_equal :always, transport.send(:smtp_starttls)
    assert_equal OpenSSL::SSL::VERIFY_PEER, transport.send(:ssl_context).verify_mode
  end

  test "Gmail still requires an application password from the environment" do
    error = assert_raises(ArgumentError) { settings_for(@env.except("SMTP_PASSWORD")) }
    assert_includes error.message, "SMTP_PASSWORD"
    refute_includes error.message, "unused-test-value"
  end

  test "a different server port authentication or identity is rejected without disclosing values" do
    { "SMTP_ADDRESS" => "other.example.test", "SMTP_PORT" => "465", "SMTP_AUTHENTICATION" => "login",
      "SMTP_USERNAME" => "other@example.test", "MAILER_FROM" => "other@example.test", "ADMIN_EMAIL" => "other@example.test" }.each do |name, value|
      error = assert_raises(ArgumentError) { settings_for(@env.merge(name => value)) }
      assert_includes error.message, name
      refute_includes error.message, value
      refute_includes error.message, "unused-test-value"
    end
  end

  test "production initialization configures the actual mailer without creating any SMTP connection" do
    code = <<~RUBY
      ENV.update("RAILS_ENV" => "production", "RACK_ENV" => "production",
        "DATABASE_URL" => "postgresql:///unused_local_boot_test", "APP_HOST" => "closed.example.test",
        "SMTP_PASSWORD" => "unused-test-value")
      %w[SMTP_ADDRESS SMTP_PORT SMTP_AUTHENTICATION SMTP_USERNAME SMTP_DOMAIN MAILER_FROM ADMIN_EMAIL SECRET_KEY_BASE_DUMMY SECRET_KEY_BASE].each { |name| ENV.delete(name) }
      require_relative "config/application"
      require "net/smtp"
      Net::SMTP.define_singleton_method(:new) { |*| raise "SMTP forbidden" }
      credentials_double = ActiveSupport::OrderedOptions.new
      credentials_double.secret_key_base = "test-only-placeholder-" * 4
      Rails.application.define_singleton_method(:credentials) { credentials_double }
      require_relative "config/environment"
      abort "Wrong delivery method" unless ActionMailer::Base.delivery_method == :order_smtp
      settings = ActionMailer::Base.order_smtp_settings
      abort "Wrong Gmail configuration" unless settings[:address] == "smtp.gmail.com" && settings[:port] == 587 &&
        settings[:user_name] == ProductionConfiguration::GMAIL_ACCOUNT && settings[:password] == "unused-test-value" &&
        settings[:enable_starttls] == :always && settings[:openssl_verify_mode] == "peer"
      abort "Wrong identity" unless Rails.application.config.x.order_email.from == ProductionConfiguration::GMAIL_ACCOUNT &&
        Rails.application.config.x.order_email.admin_email == ProductionConfiguration::GMAIL_ACCOUNT
      puts "Production Gmail configured without SMTP"
    RUBY
    output, status = Open3.capture2e(RbConfig.ruby, "-e", code, chdir: Rails.root)
    assert status.success?, output
    assert_includes output, "Production Gmail configured without SMTP"
  end

  private

  def settings_for(env)
    ProductionConfiguration.gmail_smtp_settings(env: env, mailer_from: env["MAILER_FROM"], admin_email: env["ADMIN_EMAIL"])
  end
end
