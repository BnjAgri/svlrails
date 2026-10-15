require "test_helper"
require_relative "../support/delivery_fakes"

class DeliveryPreviewsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  test "all routes require authentication and an administrator role" do
    get admin_delivery_preview_path
    assert_redirected_to new_user_session_path
    post admin_delivery_preview_path, params: { delivery: DeliveryFakes.attributes }
    assert_redirected_to new_user_session_path
    post select_admin_delivery_preview_path, params: { delivery: DeliveryFakes.attributes }
    assert_redirected_to new_user_session_path
    sign_in users(:customer)
    [ :get, :post ].each do |verb|
      public_send(verb, admin_delivery_preview_path)
      assert_response :forbidden
    end
    post select_admin_delivery_preview_path
    assert_response :forbidden
  end

  test "preview is private noindexed and disconnected from purchases" do
    sign_in users(:admin)
    get admin_delivery_preview_path
    assert_response :success
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_equal "noindex, nofollow", response.headers["X-Robots-Tag"]
    assert_select "meta[name=robots][content='noindex, nofollow']"
    assert_select "body.svl-public"
    assert_select "input[type=radio]", count: 2
    assert_select "form[action=?]", checkout_path, count: 0
    assert_select "script[src*='mondialrelay']", count: 0
    assert_includes response.body, "3,90"
    assert_includes response.body, "8,90"
  end

  test "default providers refuse unavailable integrations and preserve all commercial data" do
    sign_in users(:admin)
    original = orders(:guest).attributes
    assert_no_enqueued_jobs do
      assert_no_difference [ "Order.count", "OrderItem.count", "CheckoutAttempt.count", "PromotionCodeRedemption.count" ] do
        post admin_delivery_preview_path, params: { delivery: DeliveryFakes.attributes }
        assert_response :unprocessable_content
      end
    end
    assert_includes response.body, "n’est pas encore configurée"
    assert_select "button[name=selection_token]", count: 0
    assert_equal original, orders(:guest).reload.attributes
  end

  test "selection uses signed references and server data while ignoring browser details" do
    sign_in users(:admin)
    service = DeliveryFakes.preparation
    Delivery::Preparation.stub(:build, service) do
      post admin_delivery_preview_path, params: { delivery: DeliveryFakes.attributes }
      assert_response :success
      assert_includes response.body, "points proposés sont fictifs"
      token = css_select("button[name=selection_token]").sole["value"]
      post select_admin_delivery_preview_path, params: { delivery: DeliveryFakes.attributes,
        selection_token: token, relay_name: "FORGED", available: true, department_code: "2A", shipping_cents: 0 }
      assert_response :success
      assert_includes response.body, "Choix revérifié pour cet aperçu"
      assert_not_includes response.body, "FORGED"
      assert_includes response.body, "Relais fictif de test"
    end
  end

  test "changed address mode or another browser cannot reuse a search token" do
    sign_in users(:admin)
    Delivery::Preparation.stub(:build, DeliveryFakes.preparation) do
      post admin_delivery_preview_path, params: { delivery: DeliveryFakes.attributes }
      token = css_select("button[name=selection_token]").sole["value"]
      post select_admin_delivery_preview_path, params: { delivery: DeliveryFakes.attributes.merge(street: "Changed"), selection_token: token }
      assert_response :unprocessable_content
      assert_includes response.body, "Relancez la recherche"
      other = open_session
      # Sign in through the same test integration helper, without sharing cookies.
      other.extend Devise::Test::IntegrationHelpers
      other.sign_in users(:admin)
      other.post select_admin_delivery_preview_path, params: { delivery: DeliveryFakes.attributes, selection_token: token }
      assert_equal 422, other.response.status
    end
  end

  test "unsafe provider HTML is escaped and no executable remote markup is used" do
    sign_in users(:admin)
    relay = DeliveryFakes::Provider.new
    relay.overrides = { "name" => "<script>alert('x')</script>" }
    Delivery::Preparation.stub(:build, DeliveryFakes.preparation(relay: relay)) do
      post admin_delivery_preview_path, params: { delivery: DeliveryFakes.attributes }
      assert_response :success
      assert_select "article script", count: 0
      assert_includes response.body, "&lt;script&gt;"
    end
  end

  test "selection endpoints retain Rails CSRF protection" do
    sign_in users(:admin)
    previous = ActionController::Base.allow_forgery_protection
    begin
      ActionController::Base.allow_forgery_protection = true
      Delivery::Preparation.stub(:build, -> { flunk "A request without CSRF must not reach delivery providers" }) do
        post admin_delivery_preview_path, params: { delivery: DeliveryFakes.attributes }
        assert_response :unprocessable_content
        post select_admin_delivery_preview_path, params: { delivery: DeliveryFakes.attributes, selection_token: "forged" }
        assert_response :unprocessable_content
      end
    ensure
      ActionController::Base.allow_forgery_protection = previous
    end
  end
end
