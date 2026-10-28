require "application_system_test_case"
require_relative "../support/commercial_checkout_live"

class CommercialCheckoutLiveSystemTest < ApplicationSystemTestCase
  include CommercialCheckoutLive
  self.use_transactional_tests = false

  setup do
    @previous_csrf = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    setup_live_checkout
  end

  teardown do
    ActionController::Base.allow_forgery_protection = @previous_csrf
    cleanup_live_checkout
    page.current_window.resize_to(1400, 1000)
  end

  test "public production factories create the Duo with CSRF then display only server confirmed payment" do
    live_browser_checkout
  end

  test "Home in Corse uses the same production checkout at mobile width" do
    page.current_window.resize_to(390, 1000)
    @department = "2B"
    @guest[:postcode] = "20200"
    live_browser_checkout(home: true)
  end

  private

  def live_browser_checkout(home: false)
    live_checkout do
      visit shop_product_url(slug: @product.slug)
      fill_in "Quantité", with: 2
      click_button "Ajouter au panier"
      assert_current_path cart_path
      click_link "Commander"
      assert_selector "h1", text: "Votre commande"
      assert_no_text "Aperçu de test"
      fill_in "E-mail", with: @guest[:email]
      fill_in "Prénom", with: @guest[:first_name]
      fill_in "guest_last_name", with: @guest[:last_name]
      fill_in "Adresse de livraison ou de recherche des relais", with: @guest[:street]
      fill_in "Code postal", with: @guest[:postcode]
      fill_in "Commune", with: @guest[:city]
      choose "guest_mode_home" if home
      click_button "Vérifier les possibilités de livraison"
      fill_in "guest_phone", with: @guest[:phone]
      click_button "Vérifier les possibilités de livraison"
      click_button home ? "Choisir Mondial Relay à domicile" : "Choisir Relais fictif HTTP"
      assert_selector "#checkout-total", text: home ? "87,90 €" : "79,00 €"
      click_button "Confirmer ce devis"
      assert_selector "#checkout-confirmation"
      click_button "Enregistrer ma commande"
      assert_selector "h1", text: "Suivi de votre commande"
      assert_button "Continuer vers le paiement"
      assert_text "paiement reste à confirmer"
      @order = CheckoutAttempt.where.not(id: @initial_attempts).sole.order
      assert @order.pending?
      assert_empty @sessions.creates
      # Exercise the existing adapter with the SDK double; the browser stays on
      # the local app. Real payment-route redirection is covered by HTTP tests.
      settings = StripeCheckoutRequest::Settings.load(attempt_token: @order.checkout_attempt.token)
      PrepareStripeCheckoutSession.new(order: @order, settings: settings).call
      transport = ActionDispatch::Integration::Session.new(Rails.application)
      signed_live_request(live_event, transport: transport)
      assert_equal 200, transport.response.status
      click_link "Actualiser le suivi"
      assert_selector "#commercial-order-status", text: "Paiement confirmé"
      assert @order.reload.paid?
      assert_equal [ false ], @sessions.transactions
      assert_equal home ? 210 : 550, @order.order_items.sole.tax_rate_bps
    end
  end
end
