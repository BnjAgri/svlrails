require "test_helper"
require "minitest/mock"
require "stringio"

class PrivateRecipeAccessIntegrationTest < ActionDispatch::IntegrationTest
  include Rails.application.routes.url_helpers

  setup do
    @username, @password = "synthetic-operator", "synthetic-private-password"
    @protected_app = PrivateRecipeAccess.new(Rails.application, username: @username, password: @password)
    @previous_secret = Rails.application.config.x.stripe.webhook_secret
    Rails.application.config.x.stripe.webhook_secret = "whsec_private_recipe_synthetic"
    @previous_switch = ENV["COMMERCIAL_CHECKOUT_ENABLED"]
    ENV.delete("COMMERCIAL_CHECKOUT_ENABLED")
    https!
  end

  teardown do
    Rails.application.config.x.stripe.webhook_secret = @previous_secret
    @previous_switch.nil? ? ENV.delete("COMMERCIAL_CHECKOUT_ENABLED") : ENV["COMMERCIAL_CHECKOUT_ENABLED"] = @previous_switch
  end

  test "anonymous pages static files and purchase actions are refused before business writes or provider calls" do
    Stripe::StripeClient.stub(:new, ->(*) { flunk "Stripe must not be constructed" }) do
      Delivery::HttpJson.stub(:new, ->(*) { flunk "Delivery HTTP must not be constructed" }) do
        assert_no_difference [ "Order.count", "CheckoutAttempt.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
          %w[/ /questions/ /robots.txt /icon.svg /assets/application.css /up /admin/orders /commande].each do |path|
            get path
            assert_response :unauthorized
            assert_equal "private, no-store", response.headers["Cache-Control"]
          end
          [ commercial_checkout_path, payment_commercial_checkout_path, prepare_payment_commercial_checkout_path ].each do |path|
            post path, params: { enabled: true, username: @username, password: @password }
            assert_response :unauthorized
          end
        end
      end
    end
  end

  test "valid Basic credentials reach pages and static files without opening checkout" do
    get questions_path, headers: authorization
    assert_response :success
    get "/icon.svg", headers: authorization
    assert_response :success
    assert_equal "private, no-store", response.headers["Cache-Control"]
    [ nil, "false" ].each do |value|
      value.nil? ? ENV.delete("COMMERCIAL_CHECKOUT_ENABLED") : ENV["COMMERCIAL_CHECKOUT_ENABLED"] = value
      assert_no_difference [ "Order.count", "CheckoutAttempt.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
        get commercial_checkout_path, headers: authorization
        assert_response :forbidden
        [ commercial_checkout_path, payment_commercial_checkout_path ].each do |path|
          post path, params: { enabled: true }, headers: authorization
          assert_response :forbidden
        end
      end
    end
  end

  test "wrong credentials are refused and no submitted authorization is recorded by request logging" do
    original_logger = Rails.logger
    log = StringIO.new
    Rails.logger = ActiveSupport::Logger.new(log)
    get questions_path, headers: authorization(password: "wrong-synthetic-password")
    assert_response :unauthorized
    get questions_path, headers: authorization
    assert_response :success
    [ @username, @password, authorization.fetch("HTTP_AUTHORIZATION"), "wrong-synthetic-password" ].each do |secret|
      assert_not_includes log.string, secret
    end
    filtered = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters).filter(
      "HTTP_AUTHORIZATION" => authorization.fetch("HTTP_AUTHORIZATION"), "REMOTE_USER" => @username,
      "RECIPE_ACCESS_USERNAME" => @username, "RECIPE_ACCESS_PASSWORD" => @password)
    assert_equal [ "[FILTERED]" ], filtered.values.uniq
  ensure
    Rails.logger = original_logger
  end

  test "the exact POST reaches the existing Stripe signature verifier with its untouched signed body" do
    payload = "{\n  \"id\": \"evt_private_synthetic\", \"type\": \"customer.created\"\n}\n"
    now = Time.current
    digest = Stripe::Webhook::Signature.compute_signature(now, payload, Rails.application.config.x.stripe.webhook_secret)
    header = Stripe::Webhook::Signature.generate_header(now, digest)
    assert_no_difference [ "Order.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
      post stripe_webhook_path, params: payload,
        headers: { "CONTENT_TYPE" => "application/json", "HTTP_STRIPE_SIGNATURE" => header }
      assert_response :ok
      assert_nil response.headers["WWW-Authenticate"]
      post stripe_webhook_path, params: payload + " ",
        headers: { "CONTENT_TYPE" => "application/json", "HTTP_STRIPE_SIGNATURE" => header }
      assert_response :bad_request
      post stripe_webhook_path, params: payload,
        headers: { "CONTENT_TYPE" => "application/json", "HTTP_STRIPE_SIGNATURE" => "invalid" }
      assert_response :bad_request
      post stripe_webhook_path, params: payload, headers: { "CONTENT_TYPE" => "application/json" }
      assert_response :bad_request
    end
  end

  test "other webhook verbs paths and forged override headers never bypass Basic" do
    %i[get head put patch delete options].each do |method|
      public_send(method, stripe_webhook_path, headers: { "HTTP_X_HTTP_METHOD_OVERRIDE" => "POST" })
      assert_response :unauthorized
    end
    %w[/webhooks/stripe/ /webhooks/stripe/extra /webhooks/stripe-other /webhooks/%73tripe].each do |path|
      post path
      assert_response :unauthorized
    end
  end

  private

  def app
    @protected_app || super
  end

  def authorization(password: @password)
    { "HTTP_AUTHORIZATION" => ActionController::HttpAuthentication::Basic.encode_credentials(@username, password) }
  end
end
