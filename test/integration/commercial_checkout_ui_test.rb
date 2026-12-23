require "test_helper"
require_relative "../support/commercial_checkout_ui"

class CommercialCheckoutUiTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  self.use_transactional_tests = false

  setup do
    @initial_attempts = CheckoutAttempt.pluck(:id)
    @product = Product.create!(name: "Pot fictif 250 g", slug: "pot-ui", sku: "TEST-UI-P250", price_cents: 3000,
      packaging_type: "Pot", net_weight_grams: 250, active: true)
    @fixture = CommercialCheckoutUi::Fixture.new(@product)
    @guest = DeliveryFakes.attributes.merge(email: "Invite@example.test", promotion_code: "")
    post cart_items_path, params: { product_id: @product.id, quantity: 2 }
  end

  teardown do
    CommercialCheckoutUi.fixture = nil
    CheckoutAttempt.where.not(id: @initial_attempts).delete_all
    PromotionCode.where(code: %w[SEUILUI EXPIREUI]).destroy_all
    @product.destroy!
  end

  test "all public actions remain closed even for admin and forged activation" do
    [ nil, users(:admin) ].each do |user|
      sign_in user if user
      assert_no_difference [ "Order.count", "CheckoutAttempt.count", "PromotionReservation.count", "StripeCheckoutAttempt.count" ] do
        get commercial_checkout_path, params: { preview: true, enabled: true }
        assert_closed
        [ search_commercial_checkout_path, quote_commercial_checkout_path, draft_commercial_checkout_path, commercial_checkout_path ].each do |path|
          post path, params: { guest: @guest, test: true, sandbox: true, commercial_checkout_enabled: true }
          assert_closed
        end
      end
    end
  end

  test "cart displays server prices French actions and a disabled commander" do
    get cart_path
    assert_select "#cart-product-#{@product.id}", text: /Pot.*250 g/m
    assert_select ".unit-price", "30,00 €"
    assert_select "#cart-subtotal", "60,00 €"
    assert_select "#cart-total-relay", "60,00 €"
    assert_select "#cart-total-home", "65,90 €"
    assert_select "button[disabled]", "Commander"
    assert_select "a[href=?]", "/checkout/new", count: 0
    assert_select "button[type=submit]", text: "Modifier"
  end

  test "guest searches verified relay gets an exact quote with promotion and terms before creating any order" do
    promotion = PromotionCode.create!(code: "SEUILUI", fixed_amount_cents: 1, active: true)
    CommercialCheckoutUi.render_with(@fixture) do
      assert_no_difference [ "Order.count", "PromotionReservation.count", "PromotionCodeRedemption.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
        get commercial_checkout_path
        assert_response :success
        assert_select "h1", "Votre commande"
        assert_select "input#guest_mode_home:not([disabled])"
        assert_select "select#guest_country_code option", count: 1
        select_relay
        assert_select "#checkout-total", "60,00 €"
        assert_select ".svl-checkout-totals", text: /Offerte/
        @guest[:promotion_code] = promotion.code
        quote_relay
        assert_select ".svl-checkout-totals", text: /59,99 €.*3,50 €/m
        assert_select "#checkout-total", "63,49 €"
        assert_select "#checkout-summary", text: /2 × Pot fictif 250 g/
        assert_select "#checkout-summary", text: /2 place Fictive/
        digest = css_select("input[name=quote_digest]").sole["value"]
        attempt = CheckoutAttempt.find_by!(token: session[:checkout_cart_token])
        assert_equal digest, CommercialQuote.new(attempt.commercial_quote_snapshot).quote_digest
        assert_select "#terms_accepted:not([checked])"
        assert_select "button", "Commander et payer 63,49 €"
      end
    end
  end

  test "home distinguishes a delivery refusal from a retryable verification failure" do
    CommercialCheckoutUi.render_with(@fixture) do
      home = @guest.merge(mode: "home")
      get commercial_checkout_path
      assert_select "input#guest_mode_relay[checked]"
      assert_select "label[for=guest_mode_relay]", text: /Recommandé.*24 h\/24 et 7 j\/7.*Pas besoin d’attendre le livreur/m
      assert_select "label[for=guest_mode_relay]", text: /En Point Relais ou Locker.*3,50 € TTC · Livraison offerte dès 60 € d’achat après remise/m
      assert_select "label[for=guest_mode_home]", text: /À domicile.*5,90 €/m
      assert_not_includes response.body, "Sous réserve de disponibilité pour votre adresse"

      @fixture.home.overrides["available"] = false
      post search_commercial_checkout_path, params: { guest: home }
      assert_response :unprocessable_content
      assert_select "#checkout-errors", text: /La livraison à domicile n’est pas disponible pour cette commande. Choisissez un Point Relais ou un Locker./
      assert_select "#checkout-total", count: 0

      @fixture.home.overrides.delete("available")
      @fixture.home.failure = Timeout::Error.new
      post search_commercial_checkout_path, params: { guest: home }
      assert_response :unprocessable_content
      assert_select "#checkout-errors", text: /La vérification de la livraison à domicile a échoué. Réessayez./
      assert_select "button[data-retry-home=true]", "Réessayer la vérification"
      assert_select "input#guest_street[value=?]", home.fetch(:street)
      @fixture.home.failure = nil
      post search_commercial_checkout_path, params: { guest: home }
      assert_response :success
      assert_select "#checkout-total", "65,90 €"
      assert_select "button[name=selection_token]", count: 0
    end
  end

  test "a guest can choose another Locker when the point address cannot be verified" do
    @fixture.relay.kind = "locker"
    @fixture.relay.failure = Delivery::Preparation::Error.new("Adresse de point de retrait invalide", code: :invalid_pickup_address)
    CommercialCheckoutUi.render_with(@fixture) do
      assert_no_difference [ "Order.count", "StripeCheckoutAttempt.count" ] do
        post quote_commercial_checkout_path, params: { guest: @guest, pickup_reference: "000042" }
        assert_response :unprocessable_content
        assert_select "#checkout-errors", text: /adresse incomplète ou invalide pour ce point de retrait.*Choisissez un autre Point Relais ou Locker/m
        assert_select "#checkout-errors", text: /Vérifiez votre adresse : numéro/, count: 0
        assert_select "#guest_street[value=?]", @guest.fetch(:street)
        assert_select "#checkout-total, input[name=selection_token]", count: 0

        @fixture.relay.failure = nil
        select_relay
        assert_select "#checkout-total", "60,00 €"
      end
    end
  end

  test "invalid or expired code requires correction and never leaves a usable summary" do
    CommercialCheckoutUi.render_with(@fixture) do
      select_relay
      [ "INCONNU", "EXPIREUI" ].each do |code|
        PromotionCode.create!(code: code, fixed_amount_cents: 10, active: true, ends_at: 1.hour.ago) if code == "EXPIREUI"
        @guest[:promotion_code] = code
        quote_relay(expected: :unprocessable_content)
        assert_select ".alert-danger", text: /inconnu|expiré/
        assert_select "#checkout-total", count: 0
        assert_nil CheckoutAttempt.find_by!(token: session[:checkout_cart_token]).commercial_quote_snapshot
      end
    end
  end

  test "email required fields unknown mode foreign and malformed input are validated by server" do
    CommercialCheckoutUi.render_with(@fixture) do
      post search_commercial_checkout_path, params: { guest: @guest.merge(email: "bad", first_name: "", postcode: "xxx", mode: "express", country_code: "BE") }
      assert_response :unprocessable_content
      assert_select ".alert-danger", text: /adresse e-mail/
      assert_select ".alert-danger", text: /cinq chiffres/
      assert_select ".alert-danger", text: /Choisissez Point Relais/
      assert_select "input#guest_email[aria-invalid=true]"
      assert_empty @fixture.relay.verifications
      assert_empty @fixture.home.verifications
    end
  end

  test "relay ids forged tokens changed address another browser and expired selections are refused" do
    CommercialCheckoutUi.render_with(@fixture) do
      [ "../points/42", "42", { id: "000042" } ].each do |reference|
        post quote_commercial_checkout_path, params: { guest: @guest, pickup_reference: reference }
        assert_response :unprocessable_content
        assert_select "#checkout-total", count: 0
      end
      post quote_commercial_checkout_path, params: { guest: @guest.merge(mode: "home"), pickup_reference: "000042" }
      assert_response :unprocessable_content
      assert_empty @fixture.home.verifications
      select_relay
      [ "000042", "forged" ].each do |forged|
        @token = forged
        quote_relay(expected: :unprocessable_content)
        assert_select ".alert-danger", text: /choix a expiré/
      end
      select_relay
      valid = @token
      @guest[:street] = "3 rue Fictive"
      quote_relay(expected: :unprocessable_content)
      assert_select ".alert-danger", text: /choix a expiré/
      other = open_session
      other.post cart_items_path, params: { product_id: @product.id, quantity: 2 }
      other.post quote_commercial_checkout_path, params: { guest: @guest.merge(street: "1 rue Fictive"), selection_token: valid }
      other.assert_response :unprocessable_content
      travel 11.minutes do
        @guest[:street] = "1 rue Fictive"
        @token = valid
        quote_relay(expected: :unprocessable_content)
      end
    end
  end

  test "the picked relay is verified for availability telephone and Corsica" do
    CommercialCheckoutUi.render_with(@fixture) do
      select_relay
      @fixture.relay.overrides["available"] = false
      quote_relay(expected: :unprocessable_content)
      assert_select ".alert-danger", text: /pas disponible/
      @fixture.relay.overrides.delete("available")
      @fixture.relay.overrides["phone_required"] = true
      post quote_commercial_checkout_path, params: { guest: @guest.merge(phone: ""), pickup_reference: "000042" }
      assert_select ".alert-danger", text: /numéro de téléphone/
      @guest[:postcode] = "20000"
      @fixture.relay.overrides.merge!("department_code" => "20", "postcode" => "20200")
      select_relay
      assert_select "input[name=selection_token]", count: 1
      @fixture.relay.failure = Delivery::Preparation::Error.new("Service indisponible, réessayez plus tard.")
      post quote_commercial_checkout_path, params: { guest: @guest, pickup_reference: "000042" }
      assert_select ".alert-danger", text: /La livraison ne peut pas être confirmée/
      assert_select "#checkout-total", count: 0
    end
  end

  test "CSRF rejects interface posts before delivery or quote writes" do
    CommercialCheckoutUi.render_with(@fixture) do
      original = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      post quote_commercial_checkout_path, params: { guest: @guest, pickup_reference: "000042" }
      assert_response :unprocessable_content
      assert_empty @fixture.relay.verifications
      assert_empty @fixture.home.verifications
    ensure
      ActionController::Base.allow_forgery_protection = original
    end
  end

  test "SQL logs filter serialized quote contact and delivery data" do
    output = StringIO.new
    previous_logger = ActiveRecord::Base.logger
    ActiveRecord::Base.logger = ActiveSupport::Logger.new(output)
    CommercialCheckoutUi.render_with(@fixture) { select_relay }
    assert_includes output.string, "commercial_quote_snapshot"
    assert_includes output.string, "[FILTERED]"
    assert_not_includes output.string, "Invite@example.test"
    assert_not_includes output.string, "invite@example.test"
    assert_not_includes output.string, "1 rue Fictive"
    assert_not_includes output.string, "0600000000"
  ensure
    ActiveRecord::Base.logger = previous_logger
  end

  test "server chooses one native focus destination for each submission and none on initial load" do
    CommercialCheckoutUi.render_with(@fixture) do
      get commercial_checkout_path
      assert_select "[autofocus]", count: 0
      select_relay
      assert_select "#checkout-summary-heading[autofocus]"
      assert_select "[autofocus]", count: 1
      post quote_commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_action: "apply" }
      assert_select "#checkout-promotion-result[autofocus]", text: /Aucun code appliqué/
      assert_select "[autofocus]", count: 1
      post search_commercial_checkout_path, params: { guest: @guest.merge(email: "invalid") }
      assert_select "#checkout-errors[autofocus] a[href='#guest_email']"
      assert_select "[autofocus]", count: 1
    end
  end

  test "customer errors hide technical details without altering service exceptions" do
    CommercialCheckoutUi.render_with(@fixture) do
      error = Delivery::Preparation::Error.new("Relais non vérifié : contrat technique", code: :service_unavailable)
      @fixture.relay.failure = error
      post quote_commercial_checkout_path, params: { guest: @guest, pickup_reference: "000042" }
      assert_response :unprocessable_content
      assert_select "#checkout-errors", text: /choisissez une autre livraison/
      assert_not_includes response.body, "contrat technique"
      assert_equal :service_unavailable, error.code
      assert_equal "Relais non vérifié : contrat technique", error.message
      assert_select "[autofocus]", count: 1
      @fixture.relay.failure = nil
      select_relay
      error = CalculateCommercialCheckout::Invalid.new(:quota_reached, "Quota et compteur techniques")
      failing_checkout = Object.new
      failing_checkout.define_singleton_method(:quote!) { |**| raise error }
      @fixture.stub(:checkout, failing_checkout) do
        quote_relay(expected: :unprocessable_content)
      end
      assert_select "#checkout-errors", text: /code promotionnel n’est plus disponible/
      assert_not_includes response.body, "Quota et compteur techniques"
      assert_equal :quota_reached, error.code
      assert_equal "Quota et compteur techniques", error.message
    end
  end

  test "checkout login preserves traced delivery and the cart while filling only blank profile fields" do
    user = users(:customer)
    user.update!(first_name: "Prénom profil", last_name: "Nom profil", address: "9 rue du Profil", postcode: "84000", city: "Ville du Profil")
    CommercialCheckoutUi.render_with(@fixture) do
      post draft_commercial_checkout_path, params: { guest: @guest.merge(email: "", first_name: "", street: "", mode: "home"),
        delivery_chosen: "1" }, headers: { "HTTP_X_SVL_ACCOUNT_MODAL" => "1" }
      assert_response :no_content
      post user_session_path, params: { user: { email: user.email, password: "password123" } },
        headers: { "HTTP_X_SVL_ACCOUNT_MODAL" => "1" }
      assert_equal commercial_checkout_path, response.parsed_body.fetch("location")
      get commercial_checkout_path
      assert_select "input#guest_first_name[value=?]", "Prénom profil"
      assert_select "input#guest_last_name[value=?]", @guest.fetch(:last_name)
      assert_select "input#guest_street[value=?]", "9 rue du Profil"
      assert_select "#guest_mode_home[checked]"
      assert_select "button[data-verify-home=true]:not([data-retry-home=true])", "Vérifier la livraison à domicile"
      assert_select "input#save_profile_address:not([checked])"
      assert_select ".svl-cart-badge", "2"
      attempt = CheckoutAttempt.find_by!(token: session[:checkout_cart_token])
      original = attempt.attributes
      get commercial_checkout_path
      assert_response :success
      assert_select "input#guest_first_name[value=?]", "Prénom profil"
      assert_equal original, attempt.reload.attributes
    end
  ensure
    user&.update!(first_name: "Customer", last_name: nil, address: nil, postcode: nil, city: nil)
  end

  test "checkout reads a retained pickup without quotes or provider calls and verifies it on explicit POST" do
    CommercialCheckoutUi.render_with(@fixture) do
      select_relay
      digest = css_select("input[name=quote_digest]").sole["value"]
      @token = css_select("input[name=selection_token]").sole["value"]
      post draft_commercial_checkout_path, params: { guest: @guest,
        selection_token: @token, quote_digest: digest }, headers: { "HTTP_X_SVL_ACCOUNT_MODAL" => "1" }
      assert_response :no_content
      post user_session_path, params: { user: { email: users(:customer).email, password: "password123" } }
      assert_redirected_to commercial_checkout_path
      attempt = CheckoutAttempt.find_by!(token: session[:checkout_cart_token])
      saved = attempt.attributes
      calls = @fixture.relay.verifications.size
      follow_redirect!
      assert_select "#checkout-resumed-pickup", text: /Relais fictif de test/
      assert_select "#checkout-total", count: 0
      get commercial_checkout_path
      assert_select "#checkout-resumed-pickup button", "Vérifier le point conservé"
      assert_equal saved, attempt.reload.attributes
      assert_equal calls, @fixture.relay.verifications.size
      assert_select "input#guest_email[value=?]", @guest.fetch(:email).downcase

      travel 11.minutes do
        post quote_commercial_checkout_path, params: { guest: @guest, quote_action: "resume_pickup" }
        assert_response :success
      end
      assert_select "#checkout-summary", text: /Relais fictif de test/
      assert_select "#terms_accepted:not([checked])"
      assert_operator @fixture.relay.verifications.size, :>, calls
      assert_nil attempt.reload.customer_draft
    end
  end

  test "opening checkout with a signed-in account does not create an attempt" do
    post user_session_path, params: { user: { email: users(:customer).email, password: "password123" } }
    CommercialCheckoutUi.render_with(@fixture) do
      assert_no_difference "CheckoutAttempt.count" do
        get commercial_checkout_path
        assert_response :success
      end
    end
  end

  test "delivery search and quote share a limit before another provider call or checkout write" do
    Rails.stub(:cache, ActiveSupport::Cache::MemoryStore.new) do
      CommercialCheckoutUi.render_with(@fixture) do
        44.times do
          post search_commercial_checkout_path, params: { guest: @guest.merge(email: "") }
          assert_response :unprocessable_content
        end
        select_relay
        attempt = CheckoutAttempt.find_by!(token: session[:checkout_cart_token])
        previous = attempt.attributes
        calls = @fixture.relay.verifications.size

        [ search_commercial_checkout_path, quote_commercial_checkout_path, commercial_checkout_path ].each do |path|
          post path, params: { guest: @guest, pickup_reference: "000042" }
          assert_response :too_many_requests
          assert_includes response.body, "Veuillez patienter avant de réessayer"
        end
        assert_equal calls, @fixture.relay.verifications.size
        assert_empty @fixture.home.verifications
        assert_equal previous, attempt.reload.attributes
      end
    end
  end

  private

  def assert_closed
    assert_response :forbidden
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_equal "noindex, nofollow", response.headers["X-Robots-Tag"]
    assert_select "main form", count: 0
  end

  def select_relay
    post quote_commercial_checkout_path, params: { guest: @guest, pickup_reference: "000042",
      name: "Nom envoyé par le navigateur", total_cents: 1, department_code: "84" }
    assert_response :success
    @token = css_select("input[name=selection_token]").sole["value"]
  end

  def quote_relay(expected: :success)
    post quote_commercial_checkout_path, params: { guest: @guest, selection_token: @token, total_cents: 1, department_code: "84" }
    assert_response expected
  end
end
