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
end
