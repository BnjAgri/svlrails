require "application_system_test_case"
require "minitest/mock"
require_relative "../support/sendcloud_label_helpers"
require_relative "../support/sendcloud_label_ui"

class AdminSendcloudLabelsSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers
  include SendcloudLabelHelpers
  self.use_transactional_tests = false
  setup { setup_label }
  teardown { cleanup_label }

  test "mobile administrator confirms corrected weight directly then sees PDF download links" do
    sign_in users(:admin)
    SendcloudLabelUi.with_service(@label_service) do
      Delivery::HttpJson.stub(:new, ->(*) { flunk "Real delivery client forbidden" }) do
        page.current_window.resize_to(390, 844)
        visit admin_order_url(@order)
        within "section[aria-labelledby=parcel-preparation-title]" do
          assert_field "Poids d’expédition (g)", with: "620"
          assert_text "240 × 280 × 50 mm"
          fill_in "Poids d’expédition (g)", with: "650"
          check "Je confirme la création de l’étiquette, potentiellement facturable lors d’une activation future."
          click_button "Créer l’étiquette simulée"
        end
        assert_text "Étiquette simulée disponible. Aucun achat réel."
        assert_text "Poids déclaré : 650 g."
        assert_link "Télécharger le PDF A4"
        assert_link "Télécharger le PDF A6 (thermique)"
        assert_no_button "Créer l’étiquette simulée"
        assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
        assert_equal "650", @label_client.purchases.sole.dig("parcels", 0, "weight", "value")
        visit admin_order_url(@order)
        assert_text "Étiquette déjà créée"
        assert_equal 1, @label_client.purchases.size
      end
    end
  end
end
