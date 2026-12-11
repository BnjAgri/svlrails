require "application_system_test_case"

class OrderProductHistoryTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "order designation survives an administrator rename and deactivation" do
    product = Product.create!(name: "Nom commandé", slug: "history", price_cents: 1750)
    order = orders(:guest)
    order.update!(subtotal_cents: 3500, total_cents: 3500)
    item = order.order_items.create!(product: product, quantity: 2, unit_price_cents: 1750)
    sign_in users(:admin)
    visit edit_admin_product_url(product)
    fill_in "Nom commercial", with: "Nom catalogue modifié"
    uncheck "Produit actif"
    click_button "Enregistrer"
    assert_text "Produit mis à jour."
    visit admin_order_url(order)
    within "tbody" do
      assert_text "Nom commandé"
      assert_no_text "Nom catalogue modifié"
      assert_text "17,50"
      assert_text "35,00"
    end
    OrderItem.where(id: item.id).update_all(product_name: nil)
    visit admin_order_url(order)
    assert_text "Nom catalogue modifié (nom actuel du catalogue ; désignation historique non enregistrée)"
  end
end
