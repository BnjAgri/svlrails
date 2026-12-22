require "application_system_test_case"

class LegalAndRequestsSystemTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  setup do
    @previous_adapter = OrderMailDeliveryJob.queue_adapter
    OrderMailDeliveryJob.queue_adapter = queue_adapter
  end

  teardown do
    OrderMailDeliveryJob.queue_adapter = @previous_adapter
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", media: "screen")
    page.current_window.resize_to(1400, 1000)
  end

  test "guest reads printable terms and submits the two distinct forms on mobile and desktop with sales closed" do
    [ 390, 1440 ].each do |width|
      page.current_window.resize_to(width, 1000)
      visit cart_url
      assert_selector "main a[href='#{terms_path}'][target='_blank']", text: "Conditions générales de vente et rétractation"
      visit terms_url
      assert_selector "h1", text: "Conditions générales de vente"
      assert_text "sous 7 jours ouvrés à compter de la confirmation du paiement"
      assert_no_text "Formulaire type de rétractation"
      assert_link "Télécharger les conditions et le formulaire (texte)", href: terms_path(format: :text)
      assert_link "Renoncer au contrat ici", href: withdrawal_path
      within("footer") do
        assert_link "CGV et rétractation", href: terms_path
        assert_no_link href: withdrawal_path
      end
      assert_selector ".svl-legal-guarantees", text: "garantie légale de conformité"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "CGV overflow at #{width}px"
      page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", media: "print")
      assert_equal "none", page.evaluate_script("getComputedStyle(document.querySelector('.svl-header')).display")
      assert_equal "none", page.evaluate_script("getComputedStyle(document.querySelector('.svl-footer')).display")
      page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", media: "screen")
      page.save_screenshot("/tmp/svl-b10e2-cgv-#{width}.png")

      within("main") { click_link "Nous contacter" }
      assert_no_selector "input[type=tel], input[type=file]"
      assert_selector "form [hidden] input[name='contact_request[message_topic]'][tabindex='-1']", visible: :hidden
      find_link("Renoncer au contrat ici").send_keys(:tab)
      assert_selector "#contact_request_name:focus"
      fill_in "contact_request_name", with: "Alice Exemple"
      fill_in "contact_request_email", with: "alice@example.test"
      fill_in "contact_request_message", with: "Une question particulière."
      assert_enqueued_jobs 1 do
        click_button "Envoyer mon message"
        assert_text "Votre message a été transmis"
      end

      within("main") { click_link "Renoncer au contrat ici" }
      fill_in "withdrawal_request_name", with: "Alice Exemple"
      fill_in "withdrawal_request_email", with: "alice@example.test"
      fill_in "withdrawal_request_purchase_details", with: "Commande de novembre, sachet de paillettes, mobile #{width}."
      assert_no_difference "WithdrawalRequest.count" do
        click_button "Vérifier ma déclaration"
        assert_text "Vérifiez votre déclaration"
      end
      find("summary", text: "Corriger ma déclaration").click
      fill_in "correction_details", with: "Commande de novembre, un sachet de paillettes — #{width}."
      click_button "Vérifier mes corrections"
      assert_text "un sachet de paillettes — #{width}"
      assert_enqueued_jobs 2 do
        assert_difference "WithdrawalRequest.count", 1 do
          click_button "Confirmer la rétractation"
          assert_current_path withdrawal_path
          assert_text "Votre déclaration de rétractation est reçue"
        end
      end
      assert_text "UTC"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Withdrawal overflow at #{width}px"
      page.save_screenshot("/tmp/svl-b10e2-retractation-#{width}.png")
      visit commercial_checkout_url
      assert_no_selector "form"
    end
  end
end
