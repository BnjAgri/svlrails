require "test_helper"
require "minitest/mock"
require_relative "../support/sendcloud_orders_helpers"

class AdminSendcloudOrdersTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActionMailer::TestHelper
  include SendcloudOrdersHelpers
  self.use_transactional_tests = false
  setup do
    setup_sendcloud_orders
    sign_in users(:admin)
  end
  teardown { cleanup_sendcloud_orders }

  test "paid commercial order uses Sendcloud tracking while rejecting the historical transition" do
    snapshot = @order.delivery_snapshot.deep_dup
    snapshot.merge!("mode" => "relay", "net_cents" => @order.shipping_cents, "policy_version" => "test")
    snapshot["selection"]["search_address"].merge!("street" => @order.shipping_address,
      "postcode" => @order.shipping_postcode, "city" => @order.shipping_city)
    snapshot["selection"]["recipient"].merge!("first_name" => @order.shipping_first_name, "last_name" => @order.shipping_last_name)
    Order.where(id: @order.id).update_all(commercial_version: "test", currency: "EUR", pricing_policy_version: "test",
      quote_digest: "a" * 64, fiscal_snapshot: { "version" => "test" }, delivery_snapshot: snapshot,
      tax_breakdown: [ { "net_cents" => @order.total_cents, "total_excl_tax_cents" => @order.total_cents, "tax_cents" => 0 } ])

    with_orders_ui do
      no_orders_network do
        assert_no_enqueued_emails { patch mark_sent_admin_order_path(@order) }
        assert_response :unprocessable_entity
        assert_select ".alert-danger", text: "Cette action historique ne traite pas le contrat commercial."
        assert @order.reload.paid?
        assert_nil @order.sent_at

        get admin_order_path(@order)
        assert_response :success
        assert_select "form[action=?]", mark_sent_admin_order_path(@order), count: 0
        assert_select "a[href='#sendcloud-title']", text: "Voir le suivi Sendcloud"
        assert_select "#sendcloud-title", text: "Suivi Sendcloud"
        assert_select "button[formaction=?]:not([disabled])", transmit_to_sendcloud_admin_order_path(@order), text: "Transmettre à Sendcloud"
        assert_empty @orders_requests

        assert_no_enqueued_emails { post transmit_to_sendcloud_admin_order_path(@order) }
        assert_redirected_to admin_order_path(@order)
        follow_redirect!
        assert_select "form[action=?] button", refresh_sendcloud_status_admin_order_path(@order), text: "Actualiser le suivi"
        @shipments = [ labeled_shipment(code: "PICKED_UP_BY_DRIVER") ]
        @orders_requests.clear
        assert_no_enqueued_emails { post refresh_sendcloud_status_admin_order_path(@order) }
        assert_response :success
        assert_select "#sendcloud-title ~ [role=status]", text: "Expédiée"
        assert_equal %w[GET GET], @orders_requests.map(&:method)
        assert @order.reload.paid?
        assert_nil @order.sent_at
        shipped_at = 1.minute.ago.change(usec: 0)
        @order.update!(status: :sent, sent_at: shipped_at)
        assert_no_enqueued_emails { post refresh_sendcloud_status_admin_order_path(@order) }
        assert_response :success
        assert_select "#sendcloud-title ~ [role=status]", text: "Expédiée"
        assert_select "form[action=?]", mark_done_admin_order_path(@order), count: 0
        assert @order.reload.sent?
        assert_equal shipped_at, @order.sent_at
      end
    end
  end

  test "administrator exports corrected weight directly then refreshes read-only logistics on demand" do
    with_orders_ui do
      no_orders_network do
        get admin_order_path(@order)
        assert_empty @orders_requests
        assert_select "button[formaction=?]", transmit_to_sendcloud_admin_order_path(@order), text: "Transmettre à Sendcloud"
        assert_select "input[name=confirm_label]", count: 0
        assert_select "[formaction$='/create_label'], a[href*='/label']", count: 0
        post transmit_to_sendcloud_admin_order_path(@order), params: { weight_grams: "650", sendcloud_order_id: 999, status: "done", price_cents: 1 }
        assert_redirected_to admin_order_path(@order)
        follow_redirect!
        assert_select "#sendcloud-title"
        assert_select "p", text: /Importée.*n’a pas été actualisé/
        assert_select "button", text: "Transmettre à Sendcloud", count: 0
        assert_select "a[href=?]", Delivery::SendcloudOrders::INCOMING_URL, text: "Commandes entrantes Sendcloud"
        assert_equal 424242, @order.reload.sendcloud_order_id
        before = @order.attributes
        @shipments = [ labeled_shipment ]
        @orders_requests.clear
        post refresh_sendcloud_status_admin_order_path(@order), params: { sendcloud_order_id: 999, status: "sent" }
        assert_response :success
        assert_equal "no-store", response.headers["Cache-Control"]
        assert_equal "strict-origin", response.headers["Referrer-Policy"]
        assert_select "[role=status]", text: "Étiquette créée"
        assert_select "p", text: /ni le dépôt du colis ni sa livraison/
        assert @orders_requests.all? { |request| request.method == "GET" }
        assert_equal before, @order.reload.attributes
        assert_not_includes response.body, "untrusted.invalid"
      end
    end
  end

  test "unpaid order never transmits and unavailable tracking remains explicit" do
    with_orders_ui do
      @order.update!(status: :pending)
      get admin_order_path(@order)
      assert_select "button[disabled]", text: "Transmettre à Sendcloud"
      post transmit_to_sendcloud_admin_order_path(@order)
      assert_response :unprocessable_entity
      assert_select ".alert-danger", text: /doit être payée/
      assert_empty @orders_requests
      post refresh_sendcloud_status_admin_order_path(@order)
      assert_response :success
      assert_select "[role=status]", count: 0 # No import ID means no tracking panel result is presented.
      assert_empty @orders_requests
    end
  end

  test "provider timeout is clear and resubmission recovers without a new import" do
    with_orders_ui do
      @import_error = Net::ReadTimeout.new
      post transmit_to_sendcloud_admin_order_path(@order), params: { weight_grams: "650" }
      assert_response :unprocessable_entity
      assert_select "p", text: /Transmission à confirmer/
      @import_error = nil
      post transmit_to_sendcloud_admin_order_path(@order)
      assert_redirected_to admin_order_path(@order)
      assert_equal 1, @orders_requests.count { |request| request.method == "POST" }
    end
  end

  test "unknown shipment status displays unavailable without changing commercial status" do
    with_orders_ui do
      import_sendcloud_order
      @shipments = [ labeled_shipment(code: "FUTURE_UNKNOWN") ]
      post refresh_sendcloud_status_admin_order_path(@order)
      assert_response :success
      assert_select "[role=status]", text: "Suivi indisponible"
      assert @order.reload.paid?
    end
  end

  test "no configured default client can accidentally use local live credentials under Rails test" do
    no_orders_network do
      post transmit_to_sendcloud_admin_order_path(@order)
      assert_response :unprocessable_entity
      assert_select ".alert-danger", text: /connexion Sendcloud n’est pas configurée/
    end
    assert_nil @order.reload.sendcloud_order_id
  end

  test "authentication administrator role and CSRF protect both actions" do
    with_orders_ui do
      sign_out users(:admin)
      [ transmit_to_sendcloud_admin_order_path(@order), refresh_sendcloud_status_admin_order_path(@order) ].each do |path|
        post path
        assert_redirected_to new_user_session_path
      end
      sign_in users(:customer)
      post transmit_to_sendcloud_admin_order_path(@order)
      assert_response :forbidden
      post refresh_sendcloud_status_admin_order_path(@order)
      assert_response :forbidden
      sign_out users(:customer)
      sign_in users(:admin)
      previous = ActionController::Base.allow_forgery_protection
      begin
        ActionController::Base.allow_forgery_protection = true
        post transmit_to_sendcloud_admin_order_path(@order)
        assert_response :unprocessable_entity
        post refresh_sendcloud_status_admin_order_path(@order)
        assert_response :unprocessable_entity
      ensure
        ActionController::Base.allow_forgery_protection = previous
      end
      users(:admin).update!(admin: false)
      post refresh_sendcloud_status_admin_order_path(@order)
      assert_response :forbidden
    end
    assert_empty @orders_requests
  end

  test "shared parcel form submits to Orders with CSRF protection enabled" do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    with_orders_ui do
      no_orders_network do
        get admin_order_path(@order)
        selector = "form[action='#{prepare_parcel_admin_order_path(@order)}'] input[name=authenticity_token]"
        token = css_select(selector).sole["value"]
        post prepare_parcel_admin_order_path(@order), params: { authenticity_token: token, weight_grams: "650" }
        assert_response :success
        token = css_select(selector).sole["value"]
        post transmit_to_sendcloud_admin_order_path(@order), params: { authenticity_token: token, weight_grams: "650" }
        assert_redirected_to admin_order_path(@order)
        assert_equal 424242, @order.reload.sendcloud_order_id
        assert_equal 650, @remote.dig("shipping_details", "measurement", "weight", "value")
      end
    end
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end
end
