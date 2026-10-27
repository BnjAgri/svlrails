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
        [ search_commercial_checkout_path, quote_commercial_checkout_path, confirm_commercial_checkout_path ].each do |path|
          post path, params: { guest: @guest, test: true, sandbox: true, commercial_checkout_enabled: true }
          assert_closed
        end
      end
    end
  end

  test "cart displays server prices packaging French actions and a disabled commander" do
    get cart_path
    assert_select "#cart-product-#{@product.id}", text: /Pot.*250 g/m
    assert_select ".unit-price", "30,00 €"
    assert_select "#cart-subtotal", "60,00 €"
    assert_select "button[disabled]", "Commander"
    assert_select "a[href=?]", "/checkout/new", count: 0
    assert_select "input[type=submit][value=Modifier]"
  end

  test "guest searches verified relay gets exact quote applies promotion and confirms without order or reservation" do
    promotion = PromotionCode.create!(code: "SEUILUI", fixed_amount_cents: 1, active: true)
    CommercialCheckoutUi.render_with(@fixture) do
      assert_no_difference [ "Order.count", "PromotionReservation.count", "PromotionCodeRedemption.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
        get commercial_checkout_path
        assert_response :success
        assert_select "h1", "Votre commande"
        assert_select "input#guest_mode_home:not([disabled])"
        assert_select "select#guest_country_code option", count: 1
        search_relay
        assert_select "#checkout-total", "60,00 €"
        assert_select ".svl-checkout-totals", text: /Offerte/
        @guest[:promotion_code] = promotion.code
        quote_relay
        assert_select ".svl-checkout-totals", text: /59,99 €.*3,90 €/m
        assert_select "#checkout-total", "63,89 €"
        assert_select "#checkout-summary", text: /2 × Pot fictif 250 g/
        assert_select "#checkout-summary", text: /2 place Fictive/
        digest = css_select("input[name=quote_digest]").sole["value"]
        post confirm_commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_digest: digest, total_cents: 1 }
        assert_response :success
        assert_select "[role=status]", text: /Devis confirmé/
        attempt = CheckoutAttempt.find_by!(token: session[:checkout_cart_token])
        assert_equal digest, CommercialQuote.new(attempt.commercial_quote_snapshot).quote_digest
        assert_equal({ "attempt_token" => attempt.token, "quote_digest" => digest }, session[:commercial_checkout_confirmation])
        assert_select "button[disabled]", "Paiement Stripe bientôt disponible"
      end
    end
  end

  test "server rejects stale changed expired and forged quotes and invalidates previous acceptance" do
    CommercialCheckoutUi.render_with(@fixture) do
      search_relay
      digest = css_select("input[name=quote_digest]").sole["value"]
      @product.update!(price_cents: 3100)
      post confirm_commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_digest: digest }
      assert_response :unprocessable_content
      assert_select ".alert-danger", text: /conditions ont changé/
      assert_select "#checkout-total", "62,00 €"
      assert_nil session[:commercial_checkout_confirmation]
      digest = css_select("input[name=quote_digest]").sole["value"]
      post confirm_commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_digest: digest }
      assert_response :success
      assert session[:commercial_checkout_confirmation]
      patch cart_item_path(@product), params: { quantity: 1 }
      assert_nil session[:commercial_checkout_confirmation]
      post confirm_commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_digest: digest }
      assert_response :unprocessable_content
      assert_nil session[:commercial_checkout_confirmation]
    end
  end

  test "invalid or expired code requires correction and never leaves a usable summary" do
    CommercialCheckoutUi.render_with(@fixture) do
      search_relay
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
      assert_empty @fixture.resolver.calls
    end
  end

  test "relay ids forged tokens changed address another browser and expired selections are refused" do
    CommercialCheckoutUi.render_with(@fixture) do
      search_relay
      [ "000042", "forged" ].each do |forged|
        @token = forged
        quote_relay(expected: :unprocessable_content)
        assert_select ".alert-danger", text: /choix a expiré/
      end
      search_relay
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

  test "closed relay unavailable provider phone requirement empty list and Corsica are explicit" do
    CommercialCheckoutUi.render_with(@fixture) do
      @fixture.relay.empty = true
      post search_commercial_checkout_path, params: { guest: @guest }
      assert_select "[role=status]", text: /Aucune livraison disponible/
      @fixture.relay.empty = false
      search_relay
      @fixture.relay.overrides["available"] = false
      quote_relay(expected: :unprocessable_content)
      assert_select ".alert-danger", text: /pas disponible/
      @fixture.relay.overrides.clear
      @fixture.relay.overrides["phone_required"] = true
      post search_commercial_checkout_path, params: { guest: @guest.merge(phone: "") }
      assert_select ".alert-danger", text: /numéro de téléphone/
      @fixture.resolver.overrides["department_code"] = "2A"
      post search_commercial_checkout_path, params: { guest: @guest }
      assert_select "button[name=selection_token]", count: 1
      @fixture.resolver.overrides.clear
      @fixture.relay.failure = Delivery::Preparation::Error.new("Service indisponible, réessayez plus tard.")
      post search_commercial_checkout_path, params: { guest: @guest }
      assert_select ".alert-danger", text: /livraison ne peut pas être confirmée/
    end
  end

  test "expired displayed quote forged digest and changed email need a fresh quote" do
    CommercialCheckoutUi.render_with(@fixture) do
      search_relay
      digest = css_select("input[name=quote_digest]").sole["value"]
      attempt = CheckoutAttempt.find_by!(token: session[:checkout_cart_token])
      attempt.update!(commercial_quoted_at: 11.minutes.ago)
      post confirm_commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_digest: digest }
      assert_response :unprocessable_content
      assert_select ".alert-danger", text: /expiré ou a changé/
      search_relay
      post confirm_commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_digest: "forged" }
      assert_response :unprocessable_content
      search_relay
      digest = css_select("input[name=quote_digest]").sole["value"]
      @guest[:email] = "different@example.test"
      post confirm_commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_digest: digest }
      assert_response :unprocessable_content
      assert_select ".alert-danger", text: /conditions ont changé/
      assert_nil session[:commercial_checkout_confirmation]
    end
  end

  test "CSRF rejects interface posts before delivery or quote writes" do
    CommercialCheckoutUi.render_with(@fixture) do
      original = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      post search_commercial_checkout_path, params: { guest: @guest }
      assert_response :unprocessable_content
      assert_empty @fixture.resolver.calls
    ensure
      ActionController::Base.allow_forgery_protection = original
    end
  end

  test "SQL logs filter serialized quote contact and delivery data" do
    output = StringIO.new
    previous_logger = ActiveRecord::Base.logger
    ActiveRecord::Base.logger = ActiveSupport::Logger.new(output)
    CommercialCheckoutUi.render_with(@fixture) { search_relay }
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
      post search_commercial_checkout_path, params: { guest: @guest }
      assert_select "h3#checkout-results-heading[autofocus][tabindex='-1']"
      assert_select "[autofocus]", count: 1
      @token = css_select("button[name=selection_token]").sole["value"]
      quote_relay
      assert_select "#checkout-summary-heading[autofocus]"
      post quote_commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_action: "apply" }
      assert_select "#checkout-promotion-result[autofocus]", text: /Aucun code appliqué/
      assert_select "[autofocus]", count: 1
      digest = css_select("input[name=quote_digest]").sole["value"]
      post confirm_commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_digest: digest }
      assert_select "#checkout-confirmation[autofocus]", text: /votre commande/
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
      post search_commercial_checkout_path, params: { guest: @guest }
      assert_response :unprocessable_content
      assert_select "#checkout-errors", text: /choisissez une autre livraison/
      assert_not_includes response.body, "contrat technique"
      assert_equal :service_unavailable, error.code
      assert_equal "Relais non vérifié : contrat technique", error.message
      assert_select "[autofocus]", count: 1
      @fixture.relay.failure = nil
      search_relay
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

  private

  def assert_closed
    assert_response :forbidden
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_equal "noindex, nofollow", response.headers["X-Robots-Tag"]
    assert_select "form", count: 0
  end

  def search_relay
    post search_commercial_checkout_path, params: { guest: @guest }
    assert_response :success
    @token = css_select("button[name=selection_token]").sole["value"]
    quote_relay
  end

  def quote_relay(expected: :success)
    post quote_commercial_checkout_path, params: { guest: @guest, selection_token: @token, total_cents: 1, department_code: "84" }
    assert_response expected
  end
end
