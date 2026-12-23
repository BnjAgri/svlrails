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
    assert_selector "label[for='delivery_mode_relay']", text: "3,50 € sous 60,00 € de produits après remise ; gratuit dès ce montant."
    assert_selector "label[for='delivery_mode_home']", text: "5,90 €, sans seuil de gratuité."
    fill_recipient
    submit_preview "Vérifier les possibilités de livraison"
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
      submit_preview "Vérifier les possibilités de livraison"
      assert_text "points proposés sont fictifs"
      assert_button "Choisir Relais fictif de test"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Mobile overflow"
      page.save_screenshot("/tmp/svl21l-delivery-preview-mobile.png")
      fill_in "Adresse", with: "3 rue Fictive"
      assert_text "Relancez la vérification"
      assert_no_button "Choisir Relais fictif de test"
      submit_preview "Vérifier les possibilités de livraison"
      submit_preview "Choisir Relais fictif de test"
      assert_text "Choix revérifié pour cet aperçu"
      assert_text "Relais fictif de test — 2 place Fictive"
      find("#delivery_mode_home").send_keys(:space)
      assert_checked_field "delivery_mode_home"
      assert_text "Relancez la vérification"
      submit_preview "Vérifier les possibilités de livraison"
      assert_button "Choisir Domicile fictif de test"
      submit_preview "Choisir Domicile fictif de test"
      assert_text "Choix revérifié pour cet aperçu"
      assert_text "Domicile fictif de test — 3 rue Fictive"
      fill_in "Adresse", with: "4 rue Fictive"
      assert_text "Relancez la vérification"
      assert_no_text "Choix revérifié pour cet aperçu"
      submit_preview "Vérifier les possibilités de livraison"
      submit_preview "Choisir Domicile fictif de test"
      assert_text "Domicile fictif de test — 4 rue Fictive"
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
      submit_preview "Vérifier les possibilités de livraison"
      assert_text "Aucun point relais disponible dans cette recherche"
      assert_no_button "Choisir Relais fictif de test"
      relay.empty = false
      submit_preview "Vérifier les possibilités de livraison"
      assert_button "Choisir Relais fictif de test"
    end
  end

  test "a Locker is identified and an address change requires a new choice" do
    sign_in users(:admin)
    locker = DeliveryFakes::Provider.new(kind: "locker")
    locker.overrides = { "name" => "Locker fictif de test", "reference" => "000043" }

    Delivery::Preparation.stub(:build, DeliveryFakes.preparation(relay: locker)) do
      visit admin_delivery_preview_url
      fill_recipient
      submit_preview "Vérifier les possibilités de livraison"
      within("article", text: "Locker fictif de test") do
        assert_selector "p", exact_text: "Locker"
      end
      submit_preview "Choisir Locker fictif de test"
      assert_text "Choix revérifié pour cet aperçu"
      assert_text "Locker fictif de test — 2 place Fictive"

      locker.overrides = { "name" => "Autre casier de test", "reference" => "000044" }
      fill_in "Adresse", with: "3 rue Fictive"
      assert_text "Relancez la vérification"
      assert_no_text "Choix revérifié pour cet aperçu"
      submit_preview "Vérifier les possibilités de livraison"
      assert_no_button "Choisir Locker fictif de test"
      submit_preview "Choisir Autre casier de test"
      assert_text "Choix revérifié pour cet aperçu"
      assert_text "Autre casier de test — 2 place Fictive"
      assert_equal 0, Order.where.not(commercial_version: nil).count
    end
  end

  private

  def submit_preview(button)
    # Native form submissions replace the document, even when the path stays the same.
    previous_document = page.evaluate_script("performance.timeOrigin")
    click_button button
    page.document.synchronize(errors: [ Capybara::ExpectationNotMet ]) do
      unless page.evaluate_script("performance.timeOrigin !== arguments[0] && document.readyState === 'complete'", previous_document)
        raise Capybara::ExpectationNotMet, "Le nouveau document de l’aperçu n’est pas chargé"
      end
    end
  end

  def fill_recipient
    fill_in "Prénom", with: "Alice"
    fill_in "Nom", with: "Exemple"
    fill_in "Adresse", with: "1 rue Fictive"
    fill_in "Code postal", with: "84000"
    fill_in "Ville", with: "Ville de test"
    fill_in "Téléphone", with: "0600000000"
  end
end
