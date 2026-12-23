require "test_helper"
require "minitest/mock"
require_relative "../support/commercial_checkout_flow"

class CommercialCheckoutConnectionTest < ActionDispatch::IntegrationTest
  include CommercialCheckoutFlow
  include Devise::Test::IntegrationHelpers
  self.use_transactional_tests = false

  setup do
    setup_checkout_flow
    post cart_items_path, params: { product_id: @product.id, quantity: 2 }
  end

  teardown { cleanup_checkout_flow }

  test "Stripe checkout location and return session ID are filtered from application logs" do
    rails_logger = Rails.logger
    controller_logger = ActionController::Base.logger
    connected_checkout do
      accept_quote
      submit_order
      @fixture.redirect_authorized = true
      output = StringIO.new
      Rails.logger = ActionController::Base.logger = ActiveSupport::Logger.new(output)

      post payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
      checkout_location = "https://checkout.stripe.com/c/pay/test"
      assert_response :see_other
      assert_redirected_to checkout_location
      session_id = current_order.stripe_checkout_attempts.sole.stripe_session_id
      assert session_id.present?
      browser_return(return: "success", session_id: session_id)
      assert_response :success

      assert_includes output.string, "Redirected to [FILTERED]"
      assert_includes output.string, "session_id=[FILTERED]"
      assert_not_includes output.string, checkout_location
      assert_not_includes output.string, session_id
    end
  ensure
    Rails.logger = rails_logger
    ActionController::Base.logger = controller_logger
  end

  test "payment rejects null and foreign origins even with a valid CSRF token" do
    connected_checkout do
      accept_quote
      assert_no_difference "SolidQueue::Job.count" do
        submit_order
      end
      @fixture.redirect_authorized = true
      previous = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      assert ActionController::Base.forgery_protection_origin_check
      get status_commercial_checkout_path, params: { attempt_token: @attempt_token }
      assert_equal "same-origin", response.headers["Referrer-Policy"]
      assert_select "meta[name=referrer]", count: 0
      token = css_select("form[action='#{payment_commercial_checkout_path}'] input[name=authenticity_token]").sole["value"]
      [ "null", "https://attacker.example" ].each do |origin|
        post payment_commercial_checkout_path, params: { attempt_token: @attempt_token, authenticity_token: token },
          headers: { "HTTP_ORIGIN" => origin }
        assert_response :unprocessable_content
        assert_empty @sessions.creates
        assert current_order.stripe_checkout_attempts.sole.prepared?
      end
    ensure
      ActionController::Base.allow_forgery_protection = previous
    end
  end

  test "public order requires the displayed terms and paid confirmation includes the accepted copy" do
    config = Rails.application.config.x.order_email
    previous_from = config.from
    config.from = "spirulineventoux@gmail.com"
    connected_checkout do
      accept_quote
      assert_select "a[href=?]", terms_path, minimum: 1
      assert_select "input[name=terms_accepted]:not([checked])"
      assert_includes response.body, SalesTerms::DELIVERY_COMMITMENT
      attributes = { guest: @guest, selection_token: @token, quote_digest: @digest, attempt_token: @attempt_token }
      assert_no_difference [ "Order.count", "SolidQueue::Job.count" ] do
        post commercial_checkout_path, params: attributes
        assert_response :unprocessable_content
        post commercial_checkout_path, params: attributes.merge(terms_accepted: "1", terms_version: "b10-e2-2026-11-18-v5")
        assert_response :unprocessable_content
      end
      submit_order
      assert_response :see_other
      order = current_order.reload
      assert_equal SalesTerms::VERSION, order.terms_version
      assert_equal SalesTerms.text, order.terms_text
      assert_equal Time.current, order.terms_accepted_at
      assert_includes order.delivery_commitment, "Livraison sous 7 jours ouvrés"
      assert_includes order.delivery_commitment, "à compter de la confirmation du paiement"
      assert_includes order.delivery_commitment, "Préparation et transport compris"
      assert_includes order.delivery_commitment, "Corse comprise"
      assert_not_includes order.delivery_commitment, "À confirmer avant publication"
      snapshot = order.terms_text
      assert_raises(ActiveRecord::ReadonlyAttributeError) { order.terms_text = "Conditions réécrites" }
      order.update!(status: :paid, paid_at: Time.current)
      SalesTerms.stub(:text, "Conditions ultérieures différentes") do
        email = OrderMailer.order_paid(order)
        attachment = email.attachments.reject(&:inline?).sole
        assert_equal "cgv-#{order.terms_version}.txt", attachment.filename
        assert_equal snapshot, attachment.decoded
        assert_includes attachment.decoded, "un pot ou sachet ayant été ouvert"
        assert_includes attachment.decoded, "ANNEXE — Formulaire type de rétractation"
        assert_includes attachment.decoded, "SIREN 533 925 681"
        assert_includes email.text_part.body.decoded, order.delivery_commitment
        assert_includes email.html_part.body.decoded, order.delivery_commitment
        assert_includes email.text_part.body.decoded, "Votre paiement a été confirmé"
        [ email.text_part, email.html_part ].each do |part|
          body = part.body.decoded
          assert_includes body, "Les conditions générales de vente acceptées et le formulaire de rétractation sont joints à cet e-mail."
          assert_includes body, config.from
          assert_includes body, "https://www.spiruline-ventoux-luberon.fr/retractation"
        end
      end
      assert_equal snapshot, order.reload.terms_text
      assert_empty @sessions.creates
    end
  ensure
    config.from = previous_from
  end

  test "guest with promotion creates atomically prepares without network then only signed webhook confirms payment" do
    connected_checkout do
      accept_quote(promotion: true)
      assert_difference [ "Order.count", "PromotionReservation.count", "StripeCheckoutAttempt.count" ], 1 do
        assert_no_difference "SolidQueue::Job.count" do
          submit_order
        end
      end
      assert_response :see_other
      order = current_order
      assert_equal 6349, order.total_cents
      assert order.promotion_reservation.held?
      assert order.stripe_checkout_attempts.sole.prepared?
      assert_empty @sessions.creates
      assert_empty @sessions.reads
      assert_nil order.paid_at
      assert_nil session[:checkout_order_id]
      follow_redirect!
      assert_select "#commercial-order-status", "Commande enregistrée"
      assert_select "#checkout-total", "63,49 €"
      assert_select ".alert-warning", "Parcours de test : aucune expédition réelle."
      assert_select "button", text: "Continuer vers le paiement de test", count: 0
      # Even a UI test capability does not authorize Stripe emission.
      post payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
      assert_response :forbidden
      assert_empty @sessions.creates
      @fixture.redirect_authorized = true
      post payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
      assert_redirected_to "https://checkout.stripe.com/c/pay/test"
      assert_equal [ false ], @sessions.transactions
      browser_return(return: "success", paid: true, payment_status: "paid", session_id: "forged")
      assert order.reload.pending?
      assert_select "#commercial-order-status", "Paiement en cours de vérification"
      assert_select "[role=status]", text: /attendons la confirmation de Stripe/
      assert_select "#commercial-order-confirmation-email", count: 0
      event = flow_paid_event(order)
      assert_difference "PromotionCodeRedemption.count", 1 do
        assert_difference "SolidQueue::Job.count", 2 do
          signed_flow_webhook(event)
          assert_response :ok
        end
      end
      assert order.reload.paid?
      assert order.paid_at
      assert order.promotion_reservation.reload.confirmed?
      assert_no_difference [ "PromotionCodeRedemption.count", "SolidQueue::Job.count" ] do
        signed_flow_webhook(event)
        assert_response :ok
      end
      browser_return
      assert_select "#commercial-order-status", "Paiement confirmé"
    end
  end

  test "purchase without promotion preserves financial snapshots on result page" do
    connected_checkout do
      accept_quote
      submit_order
      order = current_order
      assert_equal [ 6000, 0, 0, 6000 ], order.attributes.values_at("subtotal_cents", "discount_cents", "shipping_cents", "total_cents")
      assert_nil order.promotion_reservation
      follow_redirect!
      assert_select "#checkout-total", "60,00 €"
      assert_select "#checkout-recipient-heading", "Destinataire"
      assert_select "#checkout-relay-heading", "Point Relais choisi"
      assert_equal "private, no-store", response.headers["Cache-Control"]
      assert_equal "same-origin", response.headers["Referrer-Policy"]
      assert_equal "noindex, nofollow", response.headers["X-Robots-Tag"]
    end
  end

  test "a forged quote digest returns a fresh total without placing an order" do
    connected_checkout do
      accept_quote
      @digest = "forged"
      assert_creation_refused
      assert_select "#checkout-total", "60,00 €"
      assert_select "#terms_accepted:not([checked])"
    end
  end

  test "changed cart invalidates acceptance before creating an order" do
    connected_checkout do
      accept_quote
      patch cart_item_path(@product), params: { quantity: 1 }
      assert_creation_refused
    end
  end

  test "expired quote and changed price require a new acceptance on the same page" do
    connected_checkout do
      accept_quote
      current_attempt.update!(commercial_quoted_at: 11.minutes.ago)
      assert_creation_refused
      assert_select "#checkout-errors", text: /récapitulatif a changé ou a expiré/
      @product.update!(price_cents: 3100)
      assert_creation_refused
      assert_select "#checkout-total", "62,00 €"
      assert_select "#checkout-pay", "Commander et payer 62,00 €"
      assert_select "#terms_accepted:not([checked])"

      @digest = css_select("input[name=quote_digest]").sole["value"]
      submit_order
      assert_response :see_other
      assert_equal 6200, current_order.total_cents
    end
  end

  test "changing the quoted email requires a new acceptance" do
    connected_checkout do
      accept_quote
      @guest[:email] = "different@example.test"
      assert_creation_refused
      assert_select "#checkout-summary", text: /different@example.test/
      assert_select "#terms_accepted:not([checked])"
    end
  end

  test "product losing availability between quote and create never creates a partial order" do
    connected_checkout do
      accept_quote(promotion: true)
      @product.update!(temporarily_unavailable: true)
      assert_creation_refused
      assert_select "#checkout-errors", text: /produits indisponibles/
    end
  end

  test "promotion exhausted after acceptance invites removing code without a partial order" do
    connected_checkout do
      accept_quote(promotion: true)
      competitor = { cart: { @product.id.to_s => 2 }, checkout_owner_token: SecureRandom.hex(32) }
      service = @fixture.checkout(competitor, "other@example.test")
      request = Delivery::Request.new(DeliveryFakes.attributes)
      token = @fixture.preparation.search(request, owner: CheckoutAttempt.session_digest(competitor)).fetch("choices").sole.fetch("selection_token")
      quote = service.quote!(request: request, token: token, promotion_code: @promotion.code)
      service.create!(request: request, token: token, quote_digest: quote.quote_digest, promotion_code: @promotion.code)
      assert_creation_refused
      assert_select "#checkout-errors", text: /code promotionnel n’est plus disponible/
      assert_not_includes response.body, "quota"
    end
  end

  test "relay losing availability after confirmation is verified again" do
    connected_checkout do
      accept_quote(promotion: true)
      @fixture.relay.overrides["available"] = false
      assert_creation_refused
      assert_select "#checkout-errors", text: /choisissez une autre livraison/
      assert_select "input[name=selection_token]", count: 0
    end
  end

  test "changing mode or the point address invalidates the previously accepted selection" do
    connected_checkout do
      accept_quote
      @guest[:mode] = "home"
      assert_creation_refused
      assert_select "#checkout-errors", text: /choix a expiré|adresse a changé|devis a expiré/
      @guest[:mode] = "relay"
      @fixture.relay.overrides["street"] = "4 place Fictive"
      assert_creation_refused
      assert_select "#checkout-errors", text: /choix a expiré|adresse a changé|devis a expiré/
    end
  end

  test "last reservation check and Stripe eligibility failure roll back with a useful form error" do
    connected_checkout do
      accept_quote(promotion: true)
      reservation = PromotionReservations.new
      reservation.define_singleton_method(:reserve!) { |**| raise PromotionReservations::Invalid, :expired }
      PromotionReservations.stub(:new, reservation) { assert_creation_refused }
      assert_select "#checkout-errors", text: /code promotionnel a expiré/
      accept_quote
      StripeCheckoutRequest.stub(:build, ->(**) { raise StripeCheckoutRequest::Invalid, :below_minimum }) do
        assert_creation_refused
      end
      assert_select "#checkout-errors", text: /réessayer plus tard/
    end
  end

  test "replay of committed command ignores expired provider and changed cart without a second order" do
    connected_checkout do
      accept_quote(promotion: true)
      submit_order
      order = current_order
      @fixture.relay.failure = Delivery::Preparation::Error.new("Unavailable")
      @product.update!(temporarily_unavailable: true)
      patch cart_item_path(@product), params: { quantity: 0 }
      @product.update!(temporarily_unavailable: false)
      post cart_items_path, params: { product_id: @product.id, quantity: 1 }
      assert_no_difference [ "Order.count", "PromotionReservation.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
        post commercial_checkout_path, params: { attempt_token: @attempt_token }
        assert_response :see_other
      end
      follow_redirect!
      assert_select "#checkout-total", "63,49 €"
      assert_equal order.id, current_attempt.order_id
      # Explicit attempt scoping resumes the original generation after a new cart.
      post prepare_payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
      assert_response :see_other
      assert_equal 1, order.stripe_checkout_attempts.count
    end
  end

  test "preparation failure after order commit resumes without creating another command" do
    connected_checkout do
      accept_quote(promotion: true)
      Order.uncached do
        PrepareStripeCheckoutSession.stub(:new, ->(**) { raise StripeOrderLock::Busy }) { submit_order }
      end
      assert_response :see_other
      order = current_order
      assert order.pending?
      assert order.promotion_reservation.held?
      assert_empty order.stripe_checkout_attempts
      follow_redirect!
      assert_select "[role=status]", text: /Votre commande est enregistrée/
      assert_select "#commercial-order-status", "Préparation du paiement en attente"
      assert_no_difference [ "Order.count", "PromotionReservation.count", "SolidQueue::Job.count" ] do
        post prepare_payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
        assert_response :see_other
      end
      assert order.stripe_checkout_attempts.sole.prepared?
      assert_empty @sessions.creates
    end
  end

  test "Stripe timeout retries the exact same generation request and key" do
    connected_checkout do
      accept_quote(promotion: true)
      submit_order
      @fixture.redirect_authorized = true
      original_create = @sessions.on_create
      @sessions.on_create = ->(*) { raise Timeout::Error, "Synthetic timeout" }
      assert_no_difference [ "Order.count", "PromotionReservation.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
        post payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
      end
      assert_response :see_other
      follow_redirect!
      assert_select "#commercial-order-status", "Préparation du paiement en attente"
      assert_select "[role=status]", text: /sans créer une autre commande/
      post prepare_payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
      assert_response :see_other
      follow_redirect!
      assert_select "#commercial-order-status", "Préparation du paiement en attente"
      assert_not_includes response.body, "Aucun paiement n’a été effectué"
      assert current_order.stripe_checkout_attempts.sole.creating?
      assert_equal 1, @sessions.creates.size
      @sessions.on_create = original_create
      post payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
      assert_redirected_to "https://checkout.stripe.com/c/pay/test"
      assert_equal @sessions.creates.first, @sessions.creates.last
      assert_equal [ false, false ], @sessions.transactions
      assert_equal 1, current_order.stripe_checkout_attempts.count
      assert current_order.promotion_reservation.held?
    end
  end

  test "invalid Checkout redirect is refused despite injected payment client" do
    connected_checkout do
      accept_quote
      submit_order
      @fixture.redirect_authorized = true
      @sessions.on_create = lambda do |*|
        remote_session(current_order.stripe_checkout_attempts.sole, id: "cs_test_flow_bad", url: "https://checkout.stripe.com.attacker.test/pay")
      end
      post payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
      assert_response :see_other
      assert_includes response.location, "/commande/status"
      assert current_order.pending?
    end
  end

  test "failed payment notification rolls back webhook then authenticated retry succeeds" do
    connected_checkout do
      accept_quote(promotion: true)
      submit_order
      @fixture.redirect_authorized = true
      post payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
      order = current_order
      event = flow_paid_event(order)
      broken = Object.new
      broken.define_singleton_method(:deliver_later) { raise "Synthetic queue failure" }
      assert_no_difference [ "SolidQueue::Job.count", "PromotionCodeRedemption.count" ] do
        OrderMailer.stub(:admin_order_paid, broken) { assert_raises(RuntimeError) { signed_flow_webhook(event) } }
      end
      assert order.reload.pending?
      assert_nil order.paid_at
      assert order.promotion_reservation.reload.held?
      browser_return
      assert_select "#commercial-order-status", "Commande enregistrée"
      signed_flow_webhook(event)
      assert_response :ok
      browser_return
      assert_select "#commercial-order-status", "Paiement confirmé"
    end
  end

  test "browser cancellation alone never cancels and uncertain Stripe retains promotion capacity" do
    connected_checkout do
      accept_quote(promotion: true)
      submit_order
      @fixture.redirect_authorized = true
      @sessions.on_create = ->(*) { raise Timeout::Error }
      post payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
      browser_return(return: "cancel")
      assert current_order.pending?
      assert_select "#commercial-order-confirmation-email", count: 0
      post cancel_commercial_checkout_path, params: { attempt_token: @attempt_token }
      assert_response :see_other
      assert current_order.pending?
      assert current_order.promotion_reservation.review?
      follow_redirect!
      assert_select "#commercial-order-status", "Paiement en cours de confirmation"
      assert_select "[role=status]", text: /N’effectuez pas un nouveau paiement/
      assert_select "button", text: "Continuer vers le paiement de test", count: 0
    end
  end

  test "cancellation before emission releases capacity through the existing orchestrator" do
    connected_checkout do
      accept_quote(promotion: true)
      submit_order
      post cancel_commercial_checkout_path, params: { attempt_token: @attempt_token }
      assert_response :see_other
      assert current_order.cancelled?
      assert current_order.promotion_reservation.released?
      follow_redirect!
      assert_select "#commercial-order-status", "Commande annulée"
      assert_empty @sessions.creates
      assert_empty @sessions.reads
    end
  end

  test "another session including admin cannot read resume pay cancel or reuse order token" do
    connected_checkout do
      accept_quote(promotion: true)
      submit_order
      @fixture.redirect_authorized = true
      other = open_session
      other.extend Devise::Test::IntegrationHelpers
      [ nil, users(:admin) ].each do |user|
        other.sign_in user if user
        assert_no_difference [ "Order.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
          other.get status_commercial_checkout_path, params: { attempt_token: @attempt_token, order_id: current_order.id }
          other.assert_response :not_found
          [ commercial_checkout_path, prepare_payment_commercial_checkout_path, payment_commercial_checkout_path, cancel_commercial_checkout_path ].each do |path|
            other.post path, params: { attempt_token: @attempt_token, guest: @guest }
            other.assert_response :not_found
          end
        end
        assert_not_includes other.response.body, @guest[:email]
      end
      assert_empty @sessions.creates
    end
  end

  test "development and production deny every action even forged parameters admin and test renderer" do
    sign_in users(:admin)
    connected_checkout do
      [ "development", "production" ].each do |environment|
        Rails.stub(:env, ActiveSupport::EnvironmentInquirer.new(environment)) do
          assert_no_difference [ "Order.count", "CheckoutAttempt.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
            get commercial_checkout_path, params: { attempt_token: "forged", enabled: true, sandbox: true }
            assert_response :forbidden
            get status_commercial_checkout_path, params: { attempt_token: "forged", enabled: true, sandbox: true }
            assert_response :not_found
            [ commercial_checkout_path, search_commercial_checkout_path, quote_commercial_checkout_path,
              prepare_payment_commercial_checkout_path,
              payment_commercial_checkout_path, cancel_commercial_checkout_path ].each do |path|
              post path, params: { attempt_token: "forged", guest: @guest, enabled: true, sandbox: true }
              assert_response :forbidden
            end
          end
        end
      end
    end
    assert_empty @sessions.creates
  end

  test "public routes are closed under Rails test without injected capability" do
    assert_no_difference [ "Order.count", "CheckoutAttempt.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
      get status_commercial_checkout_path, params: { attempt_token: "forged" }
      assert_response :not_found
      [ commercial_checkout_path, prepare_payment_commercial_checkout_path, payment_commercial_checkout_path, cancel_commercial_checkout_path ].each do |path|
        post path, params: { attempt_token: "forged", guest: @guest, enabled: true }
        assert_response :forbidden
      end
    end
  end

  test "unknown missing and other cart references never fall back to the current order" do
    connected_checkout do
      accept_quote
      submit_order
      [ nil, "unknown-token", [ @attempt_token ] ].each do |token|
        get status_commercial_checkout_path, params: { attempt_token: token }
        assert_response :not_found
        post commercial_checkout_path, params: { attempt_token: token, guest: @guest }
        assert_response :not_found
      end
    end
  end

  test "new mutation actions retain CSRF protection before any provider work" do
    connected_checkout do
      accept_quote
      original = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      assert_no_difference [ "Order.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
        [ commercial_checkout_path, prepare_payment_commercial_checkout_path, payment_commercial_checkout_path, cancel_commercial_checkout_path ].each do |path|
          post path, params: { attempt_token: @attempt_token, guest: @guest }
          assert_response :unprocessable_content
        end
      end
      assert_empty @sessions.creates
    ensure
      ActionController::Base.allow_forgery_protection = original
    end
  end

  test "signed-in purchase keeps the profile by default and proposes a checked prior relay" do
    user = users(:customer)
    user.update!(address: "9 rue du Profil", postcode: "84100", city: "Ville du Profil")
    @guest[:email] = user.email
    sign_in user
    connected_checkout do
      accept_quote
      submit_order
      order = current_order
      assert_equal user, order.user
      assert_equal "2 place Fictive", order.shipping_address
      assert_equal "9 rue du Profil", user.reload.address
      order.update!(status: :paid, paid_at: Time.current)
      post cart_items_path, params: { product_id: @product.id, quantity: 2 }

      get commercial_checkout_path
      assert_select "button[value=check_previous_pickup]", "Vérifier mon dernier point de retrait"
      post quote_commercial_checkout_path, params: { guest: @guest, quote_action: "check_previous_pickup" }
      assert_select "#checkout-previous-pickup", text: /Relais fictif de test/
      assert_select "#checkout-pay", count: 0
      token = css_select("#pickup_candidate_token").sole["value"]
      post quote_commercial_checkout_path, params: { guest: @guest, quote_action: "confirm_previous_pickup", pickup_candidate_token: token }
      assert_select "#checkout-summary", text: /Relais fictif de test/
      assert_select "#checkout-pay"

      @fixture.relay.overrides["available"] = false
      post quote_commercial_checkout_path, params: { guest: @guest, quote_action: "check_previous_pickup" }
      assert_response :unprocessable_content
      assert_select "#checkout-errors", text: /n’est plus disponible/
      assert_select "button", "Choisir mon Point Relais ou Locker"
      assert_select "#checkout-pay", count: 0

      @fixture.relay.overrides.delete("available")
      accept_quote
      post commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_digest: @digest,
        attempt_token: @attempt_token, terms_accepted: "1", terms_version: SalesTerms::VERSION, save_profile_address: "1" }
      assert_response :see_other
      assert_equal @guest.fetch(:street), user.reload.address
    end
  ensure
    user&.update!(address: nil, postcode: nil, city: nil)
  end

  test "a guest can consent after payment and another purchase preserves the existing consent" do
    @guest[:email] = "newsletter-checkout-guest@example.test"
    connected_checkout do
      accept_quote
      submit_order
      assert_nil current_order.user_id
      browser_return(return: "success")
      assert_select "#newsletter", count: 0
      assert_no_difference "NewsletterSubscription.count" do
        subscribe_to_newsletter("1")
        assert_response :not_found
      end

      pay_current_order
      browser_return
      assert_select "label[for=newsletter_consent]", NewsletterSubscription::ORDER_CONFIRMATION_TEXT
      assert_select "#newsletter_consent:not([checked])"
      assert_no_difference "NewsletterSubscription.count" do
        subscribe_to_newsletter(nil)
        assert_response :see_other
      end

      assert_difference "NewsletterSubscription.count", 1 do
        subscribe_to_newsletter("1", email: "ignored@example.test")
        assert_response :see_other
      end
      follow_redirect!
      assert_select "[role=status]", text: "Votre inscription à la newsletter est confirmée."
      subscription = NewsletterSubscription.find_by!(email: @guest[:email])
      initial_consent = subscription.consented_at
      assert_equal Time.current, initial_consent
      assert_equal NewsletterSubscription::ORDER_CONFIRMATION_TEXT, subscription.consent_text
      assert_equal "confirmation_commande", subscription.consent_source
      assert subscription.active?

      travel 1.day do
        post cart_items_path, params: { product_id: @product.id, quantity: 2 }
        @guest[:email] = @guest[:email].upcase
        accept_quote
        submit_order
        pay_current_order
        assert_no_difference "NewsletterSubscription.count" do
          subscribe_to_newsletter(nil)
          assert_response :see_other
          assert subscription.reload.active?
          subscribe_to_newsletter("1")
          assert_response :see_other
        end
      end
      assert_equal initial_consent, subscription.reload.consented_at
      assert_equal subscription.created_at, subscription.updated_at
    end
  ensure
    NewsletterSubscription.where(email: @guest[:email]).delete_all
  end

  test "a signed-in buyer can consent after payment and another session cannot use the confirmation" do
    buyer = users(:customer)
    @guest[:email] = buyer.email
    sign_in buyer
    connected_checkout do
      accept_quote
      submit_order
      assert_equal buyer, current_order.user
      pay_current_order
      assert_no_difference "NewsletterSubscription.count" do
        other_browser = open_session
        other_browser.post subscribe_newsletter_commercial_checkout_path, params: { attempt_token: @attempt_token, newsletter_consent: "1" }
        assert_equal 404, other_browser.response.status
      end
      assert_difference "NewsletterSubscription.count", 1 do
        subscribe_to_newsletter("1")
        assert_response :see_other
      end
      subscription = NewsletterSubscription.find_by!(email: buyer.email)
      assert subscription.active?
      token = subscription.generate_token_for(:unsubscribe)
      travel 1.hour do
        post newsletter_unsubscribe_path, params: { token: token }
        assert_response :see_other
        assert subscription.reload.withdrawn?
        subscribe_to_newsletter(nil)
        assert_response :see_other
        assert subscription.reload.withdrawn?
        assert_no_difference "NewsletterSubscription.count" do
          subscribe_to_newsletter("1")
          assert_response :see_other
        end
        assert subscription.reload.active?
        assert_equal Time.current, subscription.consented_at
        assert_nil subscription.withdrawn_at
      end
    end
  ensure
    NewsletterSubscription.where(email: @guest[:email]).delete_all
  end

  private

  def pay_current_order
    order = current_order
    PrepareStripeCheckoutSession.new(order: order, client: @fixture.client).call
    signed_flow_webhook(flow_paid_event(order))
    assert_response :ok
    assert order.reload.paid?
  end

  def subscribe_to_newsletter(consent, **attributes)
    post subscribe_newsletter_commercial_checkout_path,
      params: { attempt_token: @attempt_token, newsletter_consent: consent }.merge(attributes)
  end

  def accept_quote(promotion: false)
    @guest[:promotion_code] = promotion ? @promotion.code : ""
    post quote_commercial_checkout_path, params: { guest: @guest, pickup_reference: "000042" }
    assert_response :success
    @token = css_select("input[name=selection_token]").sole["value"]
    @digest = css_select("input[name=quote_digest]").sole["value"]
    @attempt_token = css_select("input[name=attempt_token]").sole["value"]
    assert_select "button", text: /Commander et payer/
  end

  def submit_order
    post commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_digest: @digest,
      attempt_token: @attempt_token, total_cents: 1, status: "paid", shipping_cents: 0,
      terms_accepted: "1", terms_version: SalesTerms::VERSION }
  end

  def assert_creation_refused
    assert_no_difference [ "Order.count", "PromotionReservation.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
      submit_order
      assert_response :unprocessable_content
    end
    assert_nil current_attempt.order_id
  end

  def current_attempt
    CheckoutAttempt.find_by!(token: @attempt_token)
  end

  def current_order
    current_attempt.order
  end

  def browser_return(**params)
    get status_commercial_checkout_path, params: params.merge(attempt_token: @attempt_token)
    assert_response :success
  end
end
