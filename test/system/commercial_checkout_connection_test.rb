require "application_system_test_case"
require_relative "../support/sendcloud_picker_browser"
require "minitest/mock"
require_relative "../support/commercial_checkout_flow"

class CommercialCheckoutConnectionSystemTest < ApplicationSystemTestCase
  include SendcloudPickerBrowser
  include CommercialCheckoutFlow
  self.use_transactional_tests = false

  setup do
    @previous_csrf = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    setup_checkout_flow
    @guest[:email] = "newsletter-#{SecureRandom.hex(6)}@example.test"
  end

  teardown do
    ActionController::Base.allow_forgery_protection = @previous_csrf
    page.driver.browser.execute_cdp("Emulation.setScriptExecutionDisabled", value: false)
    NewsletterSubscription.where(email: @guest[:email]).delete_all
    cleanup_checkout_flow
    page.current_window.resize_to(1400, 1000)
  end

  test "guest promotion command and webhook result work with keyboard at 390px" do
    connected_browser_flow(width: 390)
  end

  test "guest command and financial confirmation work without JavaScript at 320px" do
    connected_browser_flow(width: 320, javascript: false)
  end

  private

  def connected_browser_flow(width:, javascript: true)
    page.current_window.resize_to(width, 1000)
    visit shop_product_url(slug: @product.slug)
    fill_in "Quantité", with: 2
    click_button "Ajouter au panier"
    assert_current_path cart_path
    page.driver.browser.execute_cdp("Emulation.setScriptExecutionDisabled", value: true) unless javascript
    connected_checkout do
      visit commercial_checkout_url
      fill_in "E-mail", with: @guest[:email]
      fill_in "Prénom", with: "Alice"
      fill_in "guest_last_name", with: "Exemple"
      fill_in "Adresse de livraison ou de recherche des relais", with: "1 rue Fictive"
      fill_in "Code postal", with: "84000"
      fill_in "Commune", with: "Ville de test"
      if javascript
        choose_pickup_point(keyboard: true)
      else
        choose "guest_mode_home"
        find("button[data-guest-checkout-target=search]").send_keys(:enter)
        assert_current_path search_commercial_checkout_path
      end
      total = javascript ? "63,49 €" : "65,89 €"
      assert_selector "#checkout-summary-heading:focus"
      fill_in "Code promotionnel", with: @promotion.code
      find("button", text: "Appliquer", exact_text: true).send_keys(:enter)
      assert_current_path quote_commercial_checkout_path unless javascript
      assert_selector "#checkout-promotion-result:focus"
      assert_selector "#checkout-total", text: total
      check "terms_accepted"
      find("button", text: /Commander et payer/).send_keys(:enter)
      assert_current_path status_commercial_checkout_path, ignore_query: true
      assert_selector "h1", text: "Suivi de votre commande"
      assert_selector "#commercial-order-status:focus", text: "Commande enregistrée"
      assert_selector "#checkout-total", text: total
      assert_text "Parcours de test : aucune expédition réelle."
      assert_text "paiement reste à confirmer"
      order = CheckoutAttempt.where.not(id: @initial_attempts).sole.order
      assert order.pending?
      assert order.promotion_reservation.held?
      assert order.stripe_checkout_attempts.sole.prepared?
      assert_empty @sessions.creates
      # Emission through the orchestrator uses only the injected SDK double.
      # The browser never navigates to an external host in this test.
      checkout_session = ActionDispatch::Integration::Session.new(Rails.application)
      token = order.checkout_attempt.token
      # Financial preparation itself is already covered by the HTTP route tests;
      # use the same frozen service generation before sending a signed webhook.
      attempt = order.stripe_checkout_attempts.sole
      PrepareStripeCheckoutSession.new(order: order, client: @fixture.client).call
      visit status_commercial_checkout_url(attempt_token: token, return: "success", session_id: attempt.reload.stripe_session_id)
      assert_selector "#commercial-order-status", text: "Paiement en cours de vérification"
      assert_no_selector "#commercial-order-confirmation-email"
      signed_flow_webhook(flow_paid_event(order), transport: checkout_session)
      assert_equal 200, checkout_session.response.status
      click_link "Actualiser le suivi"
      assert_selector "h1", text: "Merci pour votre commande !"
      assert_selector "#commercial-order-status", text: "Paiement confirmé"
      assert_selector "#commercial-order-number", text: "Commande n° #{order.id}"
      assert_selector "#commercial-order-confirmation-email", text: "conditions générales de vente"
      assert_unchecked_field NewsletterSubscription::ORDER_CONFIRMATION_TEXT
      check NewsletterSubscription::ORDER_CONFIRMATION_TEXT
      find_button("M’inscrire").send_keys(:enter)
      assert_current_path(status_commercial_checkout_path, ignore_query: true) { |url| url.fragment == "newsletter" }
      assert_selector ".alert-success[role=status]", text: "Votre inscription à la newsletter est confirmée."
      assert NewsletterSubscription.find_by!(email: @guest[:email]).active?
      assert order.reload.paid?
      assert order.promotion_reservation.reload.confirmed?
      assert_equal [ false ], @sessions.transactions
      assert_equal attempt.id, order.stripe_checkout_attempts.sole.id
      # CDP layout inspection works even when document scripts are disabled.
      metrics = page.driver.browser.execute_cdp("Page.getLayoutMetrics")
      assert_operator metrics.fetch("cssContentSize").fetch("width"), :<=, width
    end
  end
end
