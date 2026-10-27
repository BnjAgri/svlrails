require "application_system_test_case"
require_relative "../support/delivery_fakes"

class DeliveryPreviewSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  setup do
    @previous_csrf = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
  end

  teardown { ActionController::Base.allow_forgery_protection = @previous_csrf }

  test "unconfigured preview offers both modes but never invents a relay" do
    sign_in users(:admin)
    visit admin_root_url
    click_link "Aperçu livraison"
    assert_text "Votre livraison"
    assert_text "Cet aperçu ne crée ni commande ni paiement"
    assert_text "3,90 €"
    assert_text "8,90 €"
    fill_recipient
    click_button "Vérifier les possibilités de livraison"
    assert_text "n’est pas encore configurée"
    assert_no_button "Choisir Relais fictif de test"
    assert_equal 0, Order.where.not(commercial_version: nil).count
  end

  test "simulated mobile selection invalidates old results after edits and supports home by keyboard" do
    sign_in users(:admin)
    Delivery::Preparation.stub(:build, DeliveryFakes.preparation) do
      page.current_window.resize_to(390, 844)
      visit admin_delivery_preview_url
      fill_recipient
      click_button "Vérifier les possibilités de livraison"
      assert_text "points proposés sont fictifs"
      assert_button "Choisir Relais fictif de test"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Mobile overflow"
      page.save_screenshot("/tmp/svl21l-delivery-preview-mobile.png")
      fill_in "Adresse", with: "3 rue Fictive"
      assert_text "Relancez la vérification"
      assert_no_button "Choisir Relais fictif de test"
      click_button "Vérifier les possibilités de livraison"
      click_button "Choisir Relais fictif de test"
      assert_text "Choix revérifié pour cet aperçu"
      find("#delivery_mode_home").send_keys(:space)
      assert_checked_field "delivery_mode_home"
      assert_text "Relancez la vérification"
      click_button "Vérifier les possibilités de livraison"
      assert_button "Choisir Domicile fictif de test"
      click_button "Choisir Domicile fictif de test"
      assert_text "Choix revérifié pour cet aperçu"
      assert_text "3 rue Fictive"
      assert_equal 0, Order.where.not(commercial_version: nil).count
    end
  ensure
    page.current_window.resize_to(1400, 1000)
  end

  test "empty provider search can be retried without a stale choice" do
    sign_in users(:admin)
    relay = DeliveryFakes::Provider.new
    relay.empty = true
    Delivery::Preparation.stub(:build, DeliveryFakes.preparation(relay: relay)) do
      visit admin_delivery_preview_url
      fill_recipient
      click_button "Vérifier les possibilités de livraison"
      assert_text "Aucun point relais disponible dans cette recherche"
      assert_no_button "Choisir Relais fictif de test"
      relay.empty = false
      click_button "Vérifier les possibilités de livraison"
      assert_button "Choisir Relais fictif de test"
    end
  end

  private

  def fill_recipient
    fill_in "Prénom", with: "Alice"
    fill_in "Nom", with: "Exemple"
    fill_in "Adresse", with: "1 rue Fictive"
    fill_in "Code postal", with: "84000"
    fill_in "Ville", with: "Ville de test"
    fill_in "Téléphone", with: "0600000000"
  end
end
