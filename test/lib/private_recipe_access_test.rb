require "test_helper"
require "minitest/mock"
require "open3"

class PrivateRecipeAccessTest < ActiveSupport::TestCase
  setup do
    @username = "synthetic-operator"
    @password = "synthetic-private-password"
    @calls = []
    @app = PrivateRecipeAccess.new(->(env) { @calls << env; [ 200, { "cache-control" => "public, max-age=3600" }, [ "protected" ] ] },
      username: @username, password: @password)
    @request = Rack::MockRequest.new(@app)
  end

  test "only correct credentials reach the app and protected responses cannot enter a public cache" do
    [ nil, credentials("wrong", @password), credentials(@username, "wrong"), "Bearer synthetic" ].each do |header|
      response = @request.get("https://recipe.example.test/", "HTTP_AUTHORIZATION" => header)
      assert_includes [ 400, 401 ], response.status
      assert_equal "private, no-store", response["cache-control"]
    end
    assert_empty @calls
    response = @request.get("https://recipe.example.test/", "HTTP_AUTHORIZATION" => credentials)
    assert_equal 200, response.status
    assert_equal "protected", response.body
    assert_equal "private, no-store", response["cache-control"]
    assert_equal 1, @calls.size
  end

  test "HTTP redirects to HTTPS before a challenge and Heroku forwarded HTTPS is accepted" do
    response = @request.get("http://recipe.example.test/commande")
    assert_equal 301, response.status
    assert_equal "https://recipe.example.test/commande", response["location"]
    assert_nil response["www-authenticate"]
    assert_empty @calls
    response = @request.get("http://recipe.example.test/", "HTTP_X_FORWARDED_PROTO" => "https")
    assert_equal 401, response.status
    response = @request.get("http://recipe.example.test/", "HTTP_X_FORWARDED_PROTO" => "https", "HTTP_AUTHORIZATION" => credentials)
    assert_equal 200, response.status
  end

  test "only the exact incoming POST webhook bypasses Basic without consuming or changing its body" do
    payload = "{\n  \"type\": \"customer.created\"\n}\n"
    response = @request.post("https://recipe.example.test/webhooks/stripe?delivery=synthetic",
      input: payload, "HTTP_STRIPE_SIGNATURE" => "synthetic-signature")
    assert_equal 200, response.status
    env = @calls.sole
    assert_equal payload, env.fetch("rack.input").read
    assert_equal "synthetic-signature", env["HTTP_STRIPE_SIGNATURE"]
    %w[GET HEAD PUT PATCH DELETE OPTIONS TRACE].each do |method|
      assert_equal 401, @request.request(method, "https://recipe.example.test/webhooks/stripe").status
    end
    %w[/webhooks/stripe/ /webhooks/stripe/extra /webhooks/stripe-other /webhooks/Stripe /webhooks/%73tripe /other/webhooks/stripe].each do |path|
      assert_equal 401, @request.post("https://recipe.example.test#{path}").status
    end
    assert_equal 1, @calls.size
  end

  test "incomplete or unusable credentials fail with names only and credentials never appear in inspection" do
    [ nil, "", " ", "name:invalid", "name\ninjected" ].each do |username|
      error = assert_raises(ArgumentError) { PrivateRecipeAccess.new(->(*) { }, username: username, password: @password) }
      assert_includes error.message, "RECIPE_ACCESS_USERNAME"
      assert_not_includes error.message, @password
    end
    [ nil, "", " ", "password\ninjected" ].each do |password|
      error = assert_raises(ArgumentError) { PrivateRecipeAccess.new(->(*) { }, username: @username, password: password) }
      assert_includes error.message, "RECIPE_ACCESS_PASSWORD"
      assert_not_includes error.message, @username
    end
    [ @username, @password, credentials ].each { |secret| assert_not_includes @app.inspect, secret }
  end

  test "the production stack redirects HTTP and protects static assets when enabled" do
    code = <<~'RUBY'
      require "tmpdir"
      require "fileutils"
      ENV.update("RAILS_ENV" => "production", "RACK_ENV" => "production",
        "DATABASE_URL" => "postgresql:///unused_local_boot_test", "APP_HOST" => "recipe.example.test",
        "SMTP_PASSWORD" => "unused-test-value", "RECIPE_ACCESS_USERNAME" => "synthetic-operator",
        "RECIPE_ACCESS_PASSWORD" => "synthetic-private-password")
      %w[SECRET_KEY_BASE_DUMMY COMMERCIAL_CHECKOUT_ENABLED].each { |key| ENV.delete(key) }
      require_relative "config/application"
      require "net/http"
      require "net/smtp"
      Net::HTTP.define_singleton_method(:new) { |*| raise "Provider HTTP forbidden" }
      Net::SMTP.define_singleton_method(:new) { |*| raise "SMTP forbidden" }
      credentials = ActiveSupport::OrderedOptions.new
      credentials.secret_key_base = "test-only-placeholder-" * 4
      Rails.application.define_singleton_method(:credentials) { credentials }
      Dir.mktmpdir("private-recipe-static") do |public_root|
        FileUtils.mkdir_p(File.join(public_root, "assets"))
        File.write(File.join(public_root, "assets", "probe.css"), "private-asset")
        Rails.application.config.paths["public"] = public_root
        require_relative "config/environment"
        stack = Rails.application.middleware.map(&:klass)
        if ENV["RECIPE_ACCESS_ENABLED"] == "true"
          abort "Wrong middleware order" unless stack.index(ActionDispatch::SSL) < stack.index(PrivateRecipeAccess) &&
            stack.index(PrivateRecipeAccess) < stack.index(ActionDispatch::Static)
        else
          abort "Implicit protection" if stack.map(&:name).include?("PrivateRecipeAccess")
        end
        request = Rack::MockRequest.new(Rails.application)
        env = { "HTTP_HOST" => "recipe.example.test", "HTTP_X_FORWARDED_PROTO" => "https" }
        response = request.get("https://recipe.example.test/assets/probe.css", env)
        abort "Wrong anonymous static access" unless response.status == (ENV["RECIPE_ACCESS_ENABLED"] == "true" ? 401 : 200)
        env["HTTP_AUTHORIZATION"] = "Basic " + ["synthetic-operator:synthetic-private-password"].pack("m0")
        response = request.get("http://recipe.example.test/up?controle=svl", env.merge("HTTP_X_FORWARDED_PROTO" => "http"))
        abort "HTTP did not redirect to HTTPS" unless response.status == 301 &&
          response["location"] == "https://recipe.example.test/up?controle=svl"
        response = request.get("http://recipe.example.test/up?controle=svl", env)
        abort "Forwarded HTTPS did not serve the page" unless response.status == 200 && response["location"].nil?
        response = request.get("https://recipe.example.test/assets/probe.css", env)
        abort "Static not served" unless response.status == 200 && response.body == "private-asset"
        if ENV["RECIPE_ACCESS_ENABLED"] == "true"
          abort "Public static cache" unless response["cache-control"] == "private, no-store"
        end
        abort "Checkout opened" if CommercialCheckoutAccess.open?
        abort "Checkout not closed" unless request.get("https://recipe.example.test/commande", env).status == 403
        puts "Production protection verified"
      end
    RUBY
    [ nil, "false", "true" ].each do |enabled|
      output, status = Open3.capture2e({ "RECIPE_ACCESS_ENABLED" => enabled }, RbConfig.ruby, "-e", code, chdir: Rails.root)
      assert status.success?, output
      assert_includes output, "Production protection verified"
      [ @username, @password, credentials ].each { |secret| assert_not_includes output, secret }
    end
    [ { "RECIPE_ACCESS_ENABLED" => "true", "RECIPE_ACCESS_PASSWORD" => "" },
      { "RECIPE_ACCESS_ENABLED" => "TRUE" } ].each do |env|
      # Keep the requested malformed values after the boot program's defaults.
      invalid_code = code.sub('require_relative "config/environment"', "ENV.update(#{env.inspect}); require_relative \"config/environment\"")
      output, status = Open3.capture2e(env, RbConfig.ruby, "-e", invalid_code, chdir: Rails.root)
      assert_not status.success?
      assert_includes output, env.key?("RECIPE_ACCESS_PASSWORD") ? "RECIPE_ACCESS_PASSWORD" : "RECIPE_ACCESS_ENABLED"
      [ @username, @password ].each { |secret| assert_not_includes output, secret }
    end
  end

  private

  def credentials(user = @username, password = @password)
    ActionController::HttpAuthentication::Basic.encode_credentials(user, password)
  end
end
