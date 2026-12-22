require "application_system_test_case"
require "minitest/mock"
require_relative "../support/sendcloud_orders_helpers"

class AdminSendcloudOrdersSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers
  include SendcloudOrdersHelpers
  self.use_transactional_tests = false
  setup { setup_sendcloud_orders }
  teardown { cleanup_sendcloud_orders }

  test "mobile administrator transmits and checks tracking without purchasing or changing Rails status" do
    sign_in users(:admin)
    with_orders_ui do
      Delivery::HttpJson.stub(:new, ->(*) { flunk "Real Delivery client forbidden" }) do
        page.current_window.resize_to(390, 844)
        visit admin_order_url(@order)
        assert_empty @orders_requests
        fill_in "Poids d’expédition (g)", with: "650"
        click_button "Transmettre à Sendcloud"
        assert_selector ".alert-success", text: "Commande transmise à Sendcloud."
        assert_text "Importée. Le suivi logistique n’a pas été actualisé"
        assert_link "Commandes entrantes Sendcloud", href: Delivery::SendcloudOrders::INCOMING_URL
        @shipments = [ labeled_shipment ]
        @orders_requests.clear
        click_button "Actualiser le suivi"
        assert_current_path refresh_sendcloud_status_admin_order_path(@order)
        within "section[aria-labelledby=sendcloud-title]" do
          assert_text "Étiquette créée"
          assert_text "ne confirme ni le dépôt du colis ni sa livraison"
        end
        assert @orders_requests.all? { |request| request.method == "GET" }
        assert @order.reload.paid?
        assert_nil @order.sent_at
        assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
      end
    end
  end

  test "the mobile admin can block from an uncertain Sendcloud response and lift the hold without transmitting" do
    previous_csrf = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    sign_in users(:admin)
    # Start ChromeDriver before the HTTP guard blocks its local readiness probe.
    page.current_window.resize_to(390, 844)
    with_orders_ui do
      no_orders_network do
        visit admin_order_url(@order)
        @import_error = Net::ReadTimeout.new
        click_button "Transmettre à Sendcloud"
        assert_current_path transmit_to_sendcloud_admin_order_path(@order)
        assert_selector "#sendcloud-title ~ p", text: /Transmission à confirmer/
        assert_equal [ "/api/v3/orders" ], @orders_requests.select { |request| request.method == "POST" }.map(&:path)
        @orders_requests.clear

        click_button "Bloquer l’expédition"
        assert_selector "#shipping-hold .alert-warning", text: "Expédition bloquée"
        assert_selector "#shipping-hold", text: "Une transmission a pu atteindre Sendcloud"
        assert_button "Transmettre à Sendcloud", disabled: true
        assert_empty @orders_requests
        assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

        click_button "Lever le blocage"
        assert_selector "#shipping-hold", text: "Blocages levés"
        assert_button "Transmettre à Sendcloud", disabled: false
        assert_empty @orders_requests
        assert @order.reload.paid?
        assert_nil @order.sent_at
      end
    end
  ensure
    ActionController::Base.allow_forgery_protection = previous_csrf
    page.current_window.resize_to(1400, 1000)
  end
end
