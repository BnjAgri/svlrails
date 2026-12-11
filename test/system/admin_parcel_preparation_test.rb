require "application_system_test_case"
require "minitest/mock"

class AdminParcelPreparationSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "administrator corrects the proposed weight on mobile without creating a label or changing the order" do
    order = orders(:guest)
    product = Product.create!(name: "Duo préparation", slug: "system-parcel-pot", sku: "SVL-PAIL-P250",
      net_weight_grams: 250, shipping_weight_grams: 300, price_cents: 3950)
    order.order_items.create!(product: product, quantity: 2, unit_price_cents: 3950)
    original = order.attributes
    sign_in users(:admin)
    Delivery::HttpJson.stub(:new, ->(*) { flunk "Delivery network forbidden" }) do
      Stripe::StripeClient.stub(:new, ->(*) { flunk "Stripe network forbidden" }) do
        page.current_window.resize_to(390, 844)
        visit admin_order_url(order)
        within "section[aria-labelledby=parcel-preparation-title]" do
          assert_text "Enveloppe à bulles E/5"
          assert_text "240 × 280 × 50 mm"
          assert_field "Poids d’expédition (g)", with: "620"
          fill_in "Poids d’expédition (g)", with: "650"
          find_field("Poids d’expédition (g)").send_keys(:tab, :enter)
        end
        assert_text "Préparation actualisée pour cette page. Aucune étiquette créée."
        within "section[aria-labelledby=parcel-preparation-title]" do
          assert_field "Poids d’expédition (g)", with: "650"
          assert_text "Poids retenu pour la préparation"
          assert_text "650 g"
          assert_text "Création d’étiquette non activée"
        end
        assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
        page.save_screenshot("/tmp/svl-ticket21pc/parcel-preparation-390.png")
        assert_equal original, order.reload.attributes
      end
    end
  end
end
