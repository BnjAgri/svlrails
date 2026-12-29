require "test_helper"
require_relative "../support/commercial_checkout_live"

class CommercialCheckoutLiveTest < ActionDispatch::IntegrationTest
  include CommercialCheckoutLive
  self.use_transactional_tests = false

  setup { setup_live_checkout }
  teardown { cleanup_live_checkout }

  test "live keys alone never open cart creation or payment and HTTP cannot select test capabilities" do
    live_checkout do
      post cart_items_path, params: { product_id: @product.id, quantity: 2 }
      [ nil, "false", "TRUE", "1" ].each do |enabled|
        enabled.nil? ? ENV.delete("COMMERCIAL_CHECKOUT_ENABLED") : ENV["COMMERCIAL_CHECKOUT_ENABLED"] = enabled
        get cart_path
        assert_select "button[disabled]", "Commander"
        assert_select "#checkout-closed", "Les commandes en ligne sont actuellement fermées."
        assert_no_difference [ "Order.count", "CheckoutAttempt.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
          get commercial_checkout_path, params: { enabled: true, sandbox: true }
          assert_response :forbidden
          assert_select "h1", "La commande en ligne est fermée"
          [ commercial_checkout_path, search_commercial_checkout_path, quote_commercial_checkout_path,
            prepare_payment_commercial_checkout_path,
            payment_commercial_checkout_path, cancel_commercial_checkout_path ].each do |path|
            post path, params: { enabled: true, test: true, sandbox: true, guest: @guest }
            assert_response :forbidden
          end
        end
      end
      ENV["COMMERCIAL_CHECKOUT_ENABLED"] = "true"
      assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckoutAccess.test_only! }
      assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckout.for_test }
      assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckoutAccess.historical!(Order.new(commercial_version: "frozen")) }
      [ [ :get, "/checkout/new" ], [ :post, "/checkout" ], [ :post, "/orders/1/payment" ] ].each do |method, path|
        assert_raises(ActionController::RoutingError) { Rails.application.routes.recognize_path(path, method: method) }
      end
      assert_equal 0, @client_constructions
      assert_empty @requests
    end
  end

  test "public pages and guest checkout show no closure announcement when sales are open" do
    live_checkout do
      post cart_items_path, params: { product_id: @product.id, quantity: 1 }
      assert_response :see_other
      paths = [ root_path, shop_path, shop_product_path(@product.slug), terms_path,
        terms_path(format: :text), withdrawal_path, cart_path, commercial_checkout_path ]
      paths.each do |path|
        get path
        assert_response :success
        assert_no_match(/(?:commandes? en ligne|ventes)[^<.\n]*ferm(?:ée?s?|és)|paiement Stripe bientôt disponible/i, response.body, path)
        assert_select "a[href=?]", commercial_checkout_path, text: "Commander" if path == cart_path
      end
      assert_select "[data-controller='guest-checkout']", text: /Commandez sans créer de compte/
      assert_select ".alert-warning", count: 0
      assert_equal 0, @client_constructions
      assert_empty @requests
    end
  end

  test "restricted and standard live server keys preserve settings without constructing a client" do
    live_checkout do
      expected = StripeCheckoutRequest::Settings.load.snapshot
      %w[rk sk].each do |prefix|
        @stripe_config.secret_key = "#{prefix}_live_synthetic#{SecureRandom.hex(12)}"
        assert CommercialCheckoutAccess.open?
        assert_equal expected, StripeCheckoutRequest::Settings.load.snapshot
      end
      assert_equal 0, @client_constructions
    end
  end

  test "production qualification rejects incomplete inconsistent configuration and rehearsal databases without exposing secrets" do
    live_checkout do
      assert CommercialCheckoutAccess.open?
      @environment.each_key.reject { |key| key.start_with?("SVL_") }.each do |key|
        original = ENV.delete(key)
        assert_not CommercialCheckoutAccess.open?, key
        ENV[key] = original
      end
      { "APP_HOST" => "https://attacker.test/path", "STRIPE_PAYMENT_METHOD_TYPES" => "card,unknown",
        "COMMERCIAL_CHECKOUT_DATABASE" => StripeSandboxAccess::DATABASE, "SVL_STRIPE_SANDBOX" => "21OB2",
        "STRIPE_MINIMUM_CENTS" => "0", "STRIPE_API_VERSION" => "invalid" }.each do |key, value|
        original = ENV[key]
        ENV[key] = value
        assert_not CommercialCheckoutAccess.open?, key
        original.nil? ? ENV.delete(key) : ENV[key] = original
      end
      %i[secret_key publishable_key webhook_secret].each do |key|
        original = @stripe_config.public_send(key)
        [ "", "sk_test_synthetic", "pk_test_synthetic" ].each do |value|
          @stripe_config.public_send("#{key}=", value)
          assert_not CommercialCheckoutAccess.open?
        end
        @stripe_config.public_send("#{key}=", original)
      end
      [ "rk_test_synthetic", "pk_live_synthetic", "rk_live_", "sk_live_", "other_live_synthetic",
        "rk_live_synthetic!", "rk_live_synthetic\n", " rk_live_synthetic", "rk_live_synthetic " ].each do |value|
        @stripe_config.secret_key = value
        assert_not CommercialCheckoutAccess.open?
      end
      assert_equal 0, @client_constructions
    end
  end

  test "Duo uses production factories measured parcel canonical owned return and signed live settlement once" do
    host! UmamiJob::HOST
    live_checkout do
      accept_live_quote(promotion: true)
      assert_equal 0, @client_constructions
      assert_difference [ "Order.count", "PromotionReservation.count", "StripeCheckoutAttempt.count" ], 1 do
        assert_no_difference "SolidQueue::Job.count" do
          create_live_order
        end
      end
      assert_equal [ 7900, 100, 0, 7800 ], @order.attributes.values_at("subtotal_cents", "discount_cents", "shipping_cents", "total_cents")
      assert_redirected_to "https://checkout.stripe.com/c/pay/test"
      assert_equal 1, @client_constructions
      assert_equal 1, @sessions.creates.size
      attempt = @order.stripe_checkout_attempts.sole
      assert attempt.open?
      assert_equal true, attempt.configuration_snapshot.fetch("livemode")
      assert_equal %w[card sepa_debit], attempt.request_payload.fetch("payment_method_types")
      assert_equal({ "enabled" => false }, attempt.request_payload.fetch("automatic_tax"))
      assert_equal "Nous avons bien reçu votre commande n°#{@order.id}. Votre paiement reste à effectuer.",
        @sessions.creates.sole.first.dig("custom_text", "submit", "message")
      assert_equal "620", @order.delivery_snapshot.dig("parcel", "parcel", "weight", "value")
      assert_equal false, @order.delivery_snapshot.dig("selection", "test_data")
      [ @stripe_config.secret_key, @stripe_config.publishable_key, @stripe_config.webhook_secret ].each do |secret|
        assert_not_includes attempt.request_payload.to_json + attempt.configuration_snapshot.to_json, secret
      end
      %w[success_url cancel_url].each do |field|
        uri = URI(attempt.request_payload.fetch(field).gsub("{CHECKOUT_SESSION_ID}", "placeholder"))
        assert_equal [ "https", ENV["APP_HOST"], 443, "/commande/status" ], [ uri.scheme, uri.host, uri.port, uri.path ]
        assert_equal @attempt_token, URI.decode_www_form(uri.query).to_h.fetch("attempt_token")
      end
      get status_commercial_checkout_path, params: { attempt_token: @attempt_token, paid: true, session_id: "forged" }
      assert_response :success
      assert @order.reload.pending?
      assert_select "button", text: "Continuer vers le paiement"
      assert_not_includes response.body, "Aperçu de test"
      events = []
      UmamiJob.stub(:record, ->(name, cents) { events << [ name, cents ] }) do
        emit_live_payment
        assert_equal [ false, false ], @sessions.transactions
        event = live_event
        signed_live_request(event, signature: false)
        assert_response :bad_request
        assert @order.reload.pending?
        assert_difference "SolidQueue::Job.count", 2 do
          signed_live_request(event)
          assert_response :ok
        end
        assert @order.reload.paid?
        assert @order.promotion_reservation.reload.confirmed?
        assert_no_difference [ "SolidQueue::Job.count", "PromotionCodeRedemption.count" ] do
          signed_live_request(event)
          assert_response :ok
        end
      end
      assert_equal [ [ "begin_payment", 7800 ], [ "purchase", 7800 ] ], events
      assert Delivery::SendcloudOrders.importable?(@order)
      assert @requests.none? { |request| request.path.match?(/orders|shipments|labels/) }
    end
  end

  test "single pot locker and Home with territorial tax preserve commercial totals" do
    [ [ 1, "relay", "84", false, 4300, 350, 550 ],
      [ 1, "relay", "84", true, 4300, 350, 550 ],
      [ 2, "relay", "84", true, 7900, 0, 550 ],
      [ 2, "home", "84", false, 8490, 590, 550 ],
      [ 2, "home", "2A", false, 8490, 590, 210 ],
      [ 2, "home", "2B", false, 8490, 590, 210 ] ].each do |quantity, mode, department, locker, total, shipping, rate|
      reset!
      live_checkout do
        accept_live_quote(quantity: quantity, mode: mode, department: department, locker: locker)
        quoted_total = css_select("#checkout-total").sole.text
        get cart_path
        assert_select "#cart-total-#{mode}", quoted_total
        create_live_order
        assert_equal [ total, shipping ], [ @order.total_cents, @order.shipping_cents ]
        assert_equal mode == "home" ? @guest.fetch(:street) : "2 rue Fictive", @order.shipping_address
        assert_equal rate, @order.order_items.sole.tax_rate_bps
        assert_equal @order.total_cents, @order.tax_breakdown.sum { |group| group.fetch("total_excl_tax_cents") + group.fetch("tax_cents") }
        assert_equal locker ? "locker" : mode, @order.delivery_snapshot.dig("selection", "service", "kind")
        emit_live_payment
        assert_equal total, @order.stripe_checkout_attempts.sole.total_cents
      end
    end
  end

  test "guest gets a quote for the selected Locker without geocoding the fictional search address" do
    @guest.merge!(street: "17 bis  chemin de l’Écart fictif", city: "Lieu-dit Fictif")
    @point["address"]["city"] = "Commune fictive du Locker"

    live_checkout do
      assert_no_difference [ "Order.count", "StripeCheckoutAttempt.count" ] do
        accept_live_quote(locker: true, point_postcode: "84200")
        assert_select "#checkout-total", "79,00 €"
        assert_select "#checkout-summary", text: /Locker choisi.*2 rue Fictive.*84200 Commune fictive du Locker/m
        attempt = CheckoutAttempt.find_by!(token: @attempt_token)
        selection = attempt.commercial_quote_snapshot.dig("delivery", "selection")
        assert_equal @guest.fetch(:street), selection.dig("search_address", "street")
        assert_equal "000042", selection.dig("service", "reference")
        assert_equal [ "panel.sendcloud.sc" ], @requests.map { |request| request.uri.host }.uniq
        assert_equal "/api/v3/service-points/000042", @requests.first.path
        assert_equal 0, @client_constructions

        @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/service-points/000042/check-availability" ]] = ->(*) { Response.new("data" => { "is_available" => false }) }
        post quote_commercial_checkout_path, params: { guest: @guest, pickup_reference: "000042" }
        assert_response :unprocessable_content
        assert_select "#checkout-errors", text: /livraison n’est pas disponible/
        assert_select "#checkout-total", count: 0
        assert_nil attempt.reload.commercial_quote_snapshot
      end
    end
  end

  test "Home submits the entered address and explains a Sendcloud rejection without inventing an address error" do
    @guest.merge!(street: "17 bis  chemin de l’Écart fictif", city: "Lieu-dit Fictif")

    live_checkout do
      assert_no_difference [ "Order.count", "StripeCheckoutAttempt.count" ] do
        accept_live_quote(mode: "home")
        assert_select "#checkout-total", "84,90 €"
        assert_select "#checkout-summary", text: /Lieu-dit Fictif/
        option_requests = @requests.select { |request| request.path == "/api/v3/shipping-options" }
        assert option_requests.any?
        option_requests.each do |request|
          address = JSON.parse(request.body).fetch("to_address")
          assert_equal @guest.values_at(:street, :postcode, :city), address.values_at("address_line_1", "postal_code", "city")
        end

        @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/shipping-options" ]] = ->(*) { Response.new("Message brut fictif", status: 422) }
        post search_commercial_checkout_path, params: { guest: @guest }
        assert_response :unprocessable_content
        assert_select "#checkout-errors", text: /Sendcloud n’a pas confirmé le devis de livraison/
        assert_select "#checkout-total", count: 0
        assert_not_includes response.body, "Message brut fictif"
        assert_equal 0, @client_constructions
      end
    end
  end

  test "closure after commit blocks creation and payment but owned returns and delayed signed settlement remain available" do
    live_checkout do
      accept_live_quote(promotion: true)
      create_live_order
      emit_live_payment
      event = live_event
      event["data"]["object"]["payment_status"] = "unpaid"
      signed_live_request(event)
      assert_response :ok
      assert @order.reload.pending?
      attempt = @order.stripe_checkout_attempts.sole
      return_path = URI(attempt.request_payload.fetch("success_url").sub("{CHECKOUT_SESSION_ID}", attempt.stripe_session_id)).request_uri
      assert_no_difference [ -> { SolidQueue::Job.count }, -> { @sessions.reads.size } ] do
        get return_path
        assert_response :success
        assert_select "h1", "Nous vérifions votre paiement"
        assert_select "#commercial-order-status", "Paiement en cours de vérification"
        assert_select "#commercial-order-number", "Commande n° #{@order.id}"
        assert_select "#commercial-order-confirmation-email", count: 0
        assert_select "form[action$='/payment']", count: 0
        refresh_path = css_select("a[href*='return=success']").sole["href"]
        assert_not_includes refresh_path, attempt.stripe_session_id
        get refresh_path
        assert_select "#commercial-order-status", "Paiement en cours de vérification"
        assert @order.reload.pending?
      end
      ENV["COMMERCIAL_CHECKOUT_ENABLED"] = "false"
      @stripe_config.secret_key = "sk_test_syntheticOnly"
      assert_no_difference [ "Order.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
        [ commercial_checkout_path, payment_commercial_checkout_path, prepare_payment_commercial_checkout_path ].each do |path|
          post path, params: { attempt_token: @attempt_token, guest: @guest }
          assert_response :forbidden
        end
        get status_commercial_checkout_path, params: { attempt_token: @attempt_token, paid: true }
        assert_response :success
        assert_select "form[action$='/payment']", count: 0
      end
      event["type"] = "checkout.session.async_payment_succeeded"
      event["data"]["object"]["payment_status"] = "paid"
      signed_live_request(event)
      assert_response :ok
      assert @order.reload.paid?
      get return_path
      assert_response :success
      assert_select "h1", "Merci pour votre commande !"
      assert_select "#commercial-order-status", "Paiement confirmé"
      assert_select "#commercial-order-number", "Commande n° #{@order.id}"
      assert_select "#commercial-order-confirmation-email", text: /#{Regexp.escape(@order.customer_email)}.*conditions générales de vente.*pièce jointe/
    end
  end

  test "signed test events mismatched generations amounts and currencies cannot authorize an unreviewed live payment" do
    live_checkout do
      accept_live_quote(promotion: true)
      create_live_order
      emit_live_payment
      event = live_event
      [ event.merge("livemode" => false), event.deep_merge("data" => { "object" => { "livemode" => false } }),
        event.deep_merge("data" => { "object" => { "metadata" => { "payment_generation" => "9" } } }) ].each do |invalid|
        signed_live_request(invalid)
        assert_includes [ 404, 422 ], response.status
        assert @order.reload.pending?
      end
      event["data"]["object"]["currency"] = "usd"
      signed_live_request(event)
      assert_response :ok
      assert @order.reload.pending?
      assert @order.payment_review_required?
      assert_not Delivery::SendcloudOrders.importable?(@order)
      assert @order.promotion_reservation.reload.review?
      event["id"] = "evt_syntheticAmountMismatch"
      event["data"]["object"].merge!("currency" => "eur", "amount_total" => @order.total_cents + 1)
      signed_live_request(event)
      assert_response :ok
      assert @order.reload.pending?
      assert_equal 2, @order.stripe_payment_incidents.count
      assert_equal [ "amount_or_currency_mismatch" ], @order.stripe_payment_incidents.distinct.pluck(:reason)
    end
  end

  test "uncertain creation retries identical live request and key and refuses a changed configuration" do
    live_checkout do
      accept_live_quote(promotion: true)
      create = @sessions.on_create
      @sessions.on_create = ->(*) { raise Stripe::APIConnectionError, "Synthetic uncertainty" }
      create_live_order
      assert_response :see_other
      assert @order.stripe_checkout_attempts.sole.creating?
      @sessions.on_create = create
      emit_live_payment
      assert_equal @sessions.creates.first, @sessions.creates.last
      assert_equal 1, @order.stripe_checkout_attempts.count
      ENV["STRIPE_ACCOUNT_ID"] = "acct_otherSynthetic"
      post payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
      assert_response :see_other
      assert @order.stripe_checkout_attempts.sole.review?
      assert_equal 2, @sessions.creates.size
    end
  end

  test "another browser cannot read prepare pay cancel or recreate an owned live order" do
    live_checkout do
      accept_live_quote
      create_live_order
      initial_clients = @client_constructions
      other = open_session
      assert_no_difference [ "Order.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
        other.get status_commercial_checkout_path, params: { attempt_token: @attempt_token }
        other.assert_response :not_found
        [ commercial_checkout_path, payment_commercial_checkout_path, prepare_payment_commercial_checkout_path,
          cancel_commercial_checkout_path ].each do |path|
          other.post path, params: { attempt_token: @attempt_token, guest: @guest }
          other.assert_response :not_found
        end
      end
      assert_equal initial_clients, @client_constructions
    end
  end

  test "unqualified delivery after accepted quote blocks the public order before reservation or Stripe" do
    live_checkout do
      accept_live_quote(promotion: true)
      @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/service-points/000042/check-availability" ]] = ->(*) { Response.new("data" => { "is_available" => false }) }
      assert_no_difference [ "Order.count", "PromotionReservation.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
        post commercial_checkout_path, params: { guest: @guest, selection_token: @token, quote_digest: @digest, attempt_token: @attempt_token }
        assert_response :unprocessable_content
      end
      assert_empty @sessions.creates
      assert_equal 0, @client_constructions
    end
  end

  test "financial cancellation uses the live client and a late payment records an incident without releasing it to Sendcloud" do
    live_checkout do
      accept_live_quote(promotion: true)
      create_live_order
      emit_live_payment
      event = live_event
      post cancel_commercial_checkout_path, params: { attempt_token: @attempt_token }
      assert_response :see_other
      assert @order.reload.cancelled?
      assert @order.promotion_reservation.reload.released?
      assert_equal 1, @sessions.expirations.size
      signed_live_request(event)
      assert_response :ok
      assert @order.reload.cancelled?
      assert_equal "late_payment", @order.stripe_payment_incidents.sole.reason
      assert @order.promotion_reservation.reload.review?
      assert_not Delivery::SendcloudOrders.importable?(@order)
    end
  end

  test "concurrent public payment requests cannot emit a second live session or generation" do
    live_checkout do
      accept_live_quote
      # Start with an order whose initial preparation failed, before any emission.
      PrepareStripeCheckoutSession.stub(:new, ->(**) { raise StripeOrderLock::Busy }) { create_live_order }
      assert_empty @order.stripe_checkout_attempts
      entered, release = Queue.new, Queue.new
      create = @sessions.on_create
      @sessions.on_create = lambda do |*args|
        entered << Order.connection.select_value("SELECT pg_backend_pid()")
        release.pop
        create.call(*args)
      end
      settings = StripeCheckoutRequest::Settings.load(attempt_token: @attempt_token)
      worker = Thread.new do
        Order.connection_pool.with_connection do
          PrepareStripeCheckoutSession.new(order: Order.find(@order.id), settings: settings).call
        end
      end
      pid = Timeout.timeout(5) { entered.pop }
      assert_not_equal pid, Order.connection.select_value("SELECT pg_backend_pid()")
      post payment_commercial_checkout_path, params: { attempt_token: @attempt_token }
      assert_response :see_other
      release << true
      assert worker.join(5)
      assert_kind_of Stripe::StripeObject, worker.value
      assert_equal 1, @sessions.creates.size
      assert_equal 1, @order.stripe_checkout_attempts.count
    ensure
      release << true if release
      worker&.join(5)
    end
  end
end
