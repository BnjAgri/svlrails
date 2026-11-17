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
      checkout_window = current_window
      terms_window = window_opened_by { find("#checkout-terms-link").click }
      within_window terms_window do
        assert_selector "h1", text: "Conditions générales de vente"
        assert_text "1784 chemin des Brunettes"
      end
      terms_window.close
      assert_equal checkout_window, current_window
      assert_current_path commercial_checkout_path
      assert_field "guest_email", with: @guest[:email]
      assert_field "guest_first_name", with: @guest[:first_name]
      assert_field "guest_last_name", with: @guest[:last_name]
      assert_field "guest_street", with: @guest[:street]
      assert_field "guest_postcode", with: @guest[:postcode]
      assert_field "guest_city", with: @guest[:city]
      assert_selector "#checkout-cart", text: "2"
      assert_selector "#checkout-cart", text: "79,00 €"
      choose "guest_mode_home" if home
      click_button "Vérifier les possibilités de livraison"
      fill_in "guest_phone", with: @guest[:phone]
      click_button "Vérifier les possibilités de livraison"
      click_button home ? "Choisir Mondial Relay à domicile" : "Choisir Relais fictif HTTP"
      assert_selector "#checkout-total", text: home ? "87,90 €" : "79,00 €"
      click_button "Confirmer ce devis"
      assert_selector "#checkout-confirmation"
      confirmed_path = page.current_path
      terms_window = window_opened_by { find("#checkout-accepted-terms-link").click }
      within_window terms_window do
        assert_text "Livraison sous 7 jours ouvrés à compter de la confirmation du paiement"
      end
      terms_window.close
      assert_current_path confirmed_path
      assert_field "guest_phone", with: @guest[:phone]
      assert_selector "#checkout-total", text: home ? "87,90 €" : "79,00 €"
      check "terms_accepted"
      assert_current_path confirmed_path
      assert_selector "#checkout-confirmation"
      assert_button "Commander avec obligation de paiement", disabled: false
      assert_selector "#checkout-delivery-commitment", text: SalesTerms::DELIVERY_COMMITMENT
      assert_no_text "À confirmer avant publication"
      if home
        focus_mobile_total
        assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
        assert page.evaluate_script("['.svl-checkout-total', '#checkout-delivery-commitment', 'button[formaction=\"/commande\"]'].every(selector => { const rect = document.querySelector(selector).getBoundingClientRect(); return rect.top >= 0 && rect.bottom <= window.innerHeight })")
        page.save_screenshot("/tmp/svl-b10e2-mobile-validation.png")
      end
      # Keep this production-factory test on the local fallback page. Successful
      # browser redirects are observed separately with Stripe navigation blocked.
      create = @sessions.on_create
      @sessions.on_create = ->(*) { raise Timeout::Error, "Synthetic Stripe timeout" }
      click_button "Commander avec obligation de paiement"
      assert_selector "h1", text: "Suivi de votre commande"
      assert_button "Continuer vers le paiement"
      assert_text "reprenez son suivi sans créer une autre commande"
      @order = CheckoutAttempt.where.not(id: @initial_attempts).sole.order
      assert @order.pending?
      assert_equal 1, @sessions.creates.size
      assert @order.stripe_checkout_attempts.sole.creating?
      @sessions.on_create = create
      assert_selector "#order-delivery-commitment", text: SalesTerms::DELIVERY_COMMITMENT
      assert_no_text "À confirmer avant publication"
      if home
        assert_selector "#commercial-order-status:focus"
        focus_mobile_total
        page.save_screenshot("/tmp/svl-b10e2-mobile-avant-stripe.png")
        layout = page.evaluate_script("['.svl-checkout-total', '#order-delivery-commitment', 'form[action=\"/commande/payment\"] button'].map(selector => { const rect = document.querySelector(selector).getBoundingClientRect(); return { selector, top: rect.top, bottom: rect.bottom, viewport: window.innerHeight } })")
        assert layout.all? { |rect| rect["top"] >= 0 && rect["bottom"] <= rect["viewport"] }, layout.inspect
      end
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
      assert_equal [ false, false ], @sessions.transactions
      assert_equal home ? 210 : 550, @order.order_items.sole.tax_rate_bps
    end
  end

  def focus_mobile_total
    page.evaluate_async_script("const done = arguments[arguments.length - 1]; document.fonts.ready.then(done)")
    page.execute_script("const row = document.querySelector('.svl-checkout-total'); window.scrollTo({ top: window.scrollY + row.getBoundingClientRect().top - 64, behavior: 'instant' })")
    page.evaluate_async_script("const done = arguments[arguments.length - 1]; requestAnimationFrame(() => requestAnimationFrame(done))")
  end
end
