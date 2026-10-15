require "application_system_test_case"

class AdminProductsSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "administrator creates edits and deactivates a product" do
    sign_in users(:admin)
    visit admin_root_url
    click_link "Produits"
    click_link "Nouveau produit"
    fill_in "Nom commercial", with: "Pot test"
    fill_in "Slug", with: "pot-test"
    fill_in "SKU", with: "POT-TEST"
    fill_in "Prix TTC en centimes", with: "3950"
    check "Produit actif"
    click_button "Enregistrer"
    assert_text "Produit créé."
    assert_text "39,50 €"
    click_link "Modifier"
    fill_in "Nom commercial", with: "Pot modifié"
    click_button "Enregistrer"
    assert_text "Pot modifié"
    click_button "Désactiver"
    assert_text "Inactif"
    assert_not Product.find_by!(sku: "POT-TEST").active?
  end
end
