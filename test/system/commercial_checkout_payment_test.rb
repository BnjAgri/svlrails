require "application_system_test_case"
require_relative "../support/commercial_checkout_flow"

class CommercialCheckoutPaymentSystemTest < ApplicationSystemTestCase
  include CommercialCheckoutFlow
  self.use_transactional_tests = false

  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ], options: { name: :checkout_payment_chrome } do |options|
    options.add_option("goog:loggingPrefs", { performance: "ALL" })
  end

  setup do
    @previous_csrf = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    setup_checkout_flow
    assert ActionController::Base.forgery_protection_origin_check
    # Observe the browser's outgoing Stripe request without contacting Stripe.
    page.driver.browser.execute_cdp("Network.enable")
    page.driver.browser.execute_cdp("Network.setBlockedURLs", urls: [ "*checkout.stripe.com*" ])
  end

  teardown do
    ActionController::Base.allow_forgery_protection = @previous_csrf
    cleanup_checkout_flow
  end

  test "native payment POST keeps CSRF protection and sends no order URL to Stripe" do
    connected_checkout do
      create_browser_order
      @fixture.redirect_authorized = true
      page.refresh
      assert_no_selector "meta[name=referrer]", visible: :all
      assert_button "Continuer vers le paiement de test"
      status_url = page.current_url
      [ nil, "invalid-token" ].each do |token|
        page.execute_script(<<~JS, token)
          const form = document.querySelector('form[action="/commande/payment"]');
          const field = form.querySelector('[name=authenticity_token]');
          if (arguments[0] === null) field.remove(); else field.value = arguments[0];
        JS
        click_button "Continuer vers le paiement de test"
        assert_text "ActionController::InvalidAuthenticityToken"
        assert_empty @sessions.creates
        visit status_url
      end
      stripe_request = follow_stripe_redirect { click_button "Continuer vers le paiement de test" }
      assert_no_stripe_referrer stripe_request
      assert_equal 1, @sessions.creates.size
      order = browser_order
      assert order.pending?
      assert order.stripe_checkout_attempts.sole.open?
      visit status_url
      assert_selector "#checkout-total", text: "60,00 €"
      stripe_request = follow_stripe_redirect { click_button "Continuer vers le paiement de test" }
      assert_no_stripe_referrer stripe_request
      assert_equal 1, @sessions.creates.size
      assert_equal 1, @sessions.reads.size
    end
  end

  test "mobile Duo goes directly to Stripe and a repeated order POST keeps one order and session" do
    direct_duo_checkout
  end

  test "mobile Home goes directly to Stripe with shipping included" do
    direct_duo_checkout(home: true)
  end

  test "Stripe timeout after order submission resumes from the saved order without reentry" do
    @product.update!(price_cents: 3950)
    @fixture.redirect_authorized = true
    create = @sessions.on_create
    @sessions.on_create = ->(*) { raise Timeout::Error, "Synthetic Stripe timeout" }
    connected_checkout do
      create_browser_order
      assert_selector "#commercial-order-status", text: "Préparation du paiement en attente"
      assert_selector "#checkout-total", text: "79,00 €"
      assert_text "Alice Exemple"
      assert_text @guest[:email]
      assert_text "Relais fictif de test"
      assert_no_selector "input[name='guest[email]']"
      order = browser_order
      assert order.pending?
      assert order.stripe_checkout_attempts.sole.creating?
      @sessions.on_create = create
      stripe_request = follow_stripe_redirect { click_button "Continuer vers le paiement de test" }
      assert_no_stripe_referrer stripe_request
      assert_equal @sessions.creates.first, @sessions.creates.last
      assert_equal 2, @sessions.creates.size
      assert_equal 1, order.stripe_checkout_attempts.count
      assert order.reload.pending?
      assert order.stripe_checkout_attempts.sole.open?
    end
  end

  private

  def create_browser_order(home: false, submit: true)
    visit shop_product_url(slug: @product.slug)
    fill_in "Quantité", with: 2
    click_button "Ajouter au panier"
    assert_current_path cart_path
    visit commercial_checkout_url
    assert_selector "h1", text: "Votre commande"
    @guest.slice(:email, :first_name, :last_name, :street, :postcode, :city).each do |field, value|
      fill_in "guest_#{field}", with: value
    end
    choose "guest_mode_home" if home
    click_button "Vérifier les possibilités de livraison"
    click_button home ? "Choisir Domicile fictif de test" : "Choisir Relais fictif de test"
    click_button "Confirmer ce devis"
    check "terms_accepted"
    return unless submit

    click_button "Commander avec obligation de paiement"
    assert_selector "h1", text: "Suivi de votre commande"
  end

  def direct_duo_checkout(home: false)
    @product.update!(price_cents: 3950)
    @fixture.redirect_authorized = true
    connected_checkout do
      create_browser_order(home: home, submit: false)
      command = page.evaluate_script("Array.from(new FormData(document.querySelector('[data-controller=guest-checkout] form')).entries())")
      stripe_request = follow_stripe_redirect { click_button "Commander avec obligation de paiement" }
      assert_no_stripe_referrer stripe_request
      assert_equal commercial_checkout_path, URI(stripe_request.fetch("redirectResponse").fetch("url")).path
      order = browser_order
      assert_equal [ 7900, home ? 890 : 0, home ? 8790 : 7900 ],
        [ order.subtotal_cents, order.shipping_cents, order.total_cents ]
      assert_equal 1, @sessions.creates.size
      assert_equal 1, order.stripe_checkout_attempts.count
      assert order.pending?
      assert_nil order.paid_at
      status_url = status_commercial_checkout_url(attempt_token: order.checkout_attempt.token)
      visit status_url
      assert_selector "#checkout-total", text: home ? "87,90 €" : "79,00 €"
      assert_button "Vérifier et annuler la commande"
      # Resubmit the original signed form, as browser history or a double click can.
      page.execute_script(<<~JS, commercial_checkout_path, command)
        const form = document.createElement('form');
        form.action = arguments[0]; form.method = 'post'; form.dataset.turbo = 'false';
        for (const [name, value] of arguments[1]) {
          const field = document.createElement('input');
          field.type = 'hidden'; field.name = name; field.value = value; form.appendChild(field);
        }
        document.body.appendChild(form); form.submit();
      JS
      assert_text "Votre commande est déjà enregistrée"
      assert_equal order.id, browser_order.id
      assert_equal 1, @sessions.creates.size
      assert_equal 1, order.stripe_checkout_attempts.count
      stripe_request = follow_stripe_redirect { click_button "Continuer vers le paiement de test" }
      assert_no_stripe_referrer stripe_request
      assert_equal 1, @sessions.creates.size
      assert_equal 1, @sessions.reads.size
    end
  end

  def browser_order
    CheckoutAttempt.where.not(id: @initial_attempts).sole.order
  end

  def follow_stripe_redirect
    source_url = URI(page.current_url).tap { |uri| uri.fragment = nil }.to_s
    page.driver.browser.logs.get(:performance)
    begin
      yield
    rescue Selenium::WebDriver::Error::UnknownError => error
      raise unless error.message.include?("net::ERR_BLOCKED_BY_CLIENT")
    end
    events = []
    redirect = Selenium::WebDriver::Wait.new(timeout: 5).until do
      events.concat(page.driver.browser.logs.get(:performance).map { |entry| JSON.parse(entry.message).fetch("message") })
      events.find do |event|
        event["method"] == "Network.requestWillBeSent" &&
          event.dig("params", "request", "url").to_s.start_with?("https://checkout.stripe.com/")
      end
    end.fetch("params")
    local_post = events.find { |event| event["method"] == "Network.requestWillBeSent" && event.dig("params", "request", "method") == "POST" }
    # Positive control: the same-origin POST carries its referrer, while the
    # subsequent cross-origin Stripe request must omit it, including the token.
    headers = local_post.fetch("params").fetch("request").fetch("headers").transform_keys(&:downcase)
    assert_equal source_url, headers.fetch("referer")
    redirect
  end

  def assert_no_stripe_referrer(event)
    assert_equal 303, event.fetch("redirectResponse").fetch("status")
    headers = event.fetch("redirectResponse").fetch("headers").transform_keys(&:downcase)
    assert_equal "same-origin", headers.fetch("referrer-policy")
    request = event.fetch("request")
    assert_equal "same-origin", request.fetch("referrerPolicy")
    assert_nil request.fetch("headers").transform_keys(&:downcase)["referer"]
  end
end
