require "application_system_test_case"

class AdminPromotionCodesSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "administrator creates edits and activates or deactivates a promotion without touching payments" do
    sign_in users(:admin)
    visit admin_root_url
    click_link "Codes promotionnels"
    assert_text "Aucun code promotionnel."
    click_link "Nouveau code"
    fill_in "Code", with: " fidelite10 "
    fill_in "Réduction en pourcentage", with: "10"
    fill_in "Minimum de produits TTC en centimes", with: "3000"
    fill_in "Nombre maximal d’utilisations", with: "50"
    check "Une utilisation par adresse email"
    click_button "Enregistrer"
    assert_text "Code promotionnel créé."
    assert_text "FIDELITE10"
    assert_text "Inactif"
    assert_text "0 / 50"
    click_link "Modifier"
    fill_in "Réduction en pourcentage", with: ""
    fill_in "Réduction fixe en centimes", with: "500"
    click_button "Enregistrer"
    assert_text "Code promotionnel mis à jour."
    assert_text "5,00 €"
    click_button "Activer"
    assert_text "Actif"
    click_button "Désactiver"
    assert_text "Inactif"
    assert_equal 0, PromotionCodeRedemption.count
  end
end
