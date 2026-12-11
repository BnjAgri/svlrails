require "test_helper"
require "minitest/mock"
require "timeout"
require_relative "../support/stripe_checkout_preparation_helpers"

class StripeSandboxBenchTest < ActionDispatch::IntegrationTest
  include StripeCheckoutPreparationHelpers
  self.use_transactional_tests = false

  setup do
    # These test-only factories are defined at load time. Load them before the
    # scoped development environment substitution, including parallel workers.
    assert_respond_to CommercialCheckout, :for_test
    assert_respond_to ProcessStripeWebhook, :for_test
    @config = Rails.application.config.x.stripe
    @old_config = [ @config.secret_key, @config.publishable_key, @config.webhook_secret ]
    @config.secret_key, @config.publishable_key, @config.webhook_secret = "sk_test_synthetic21ob2", "pk_test_synthetic21ob2", "whsec_synthetic21ob2"
    @old_env = ENV.to_h.slice("SVL_STRIPE_SANDBOX", "SVL_STRIPE_SANDBOX_ACCOUNT")
    ENV["SVL_STRIPE_SANDBOX"], ENV["SVL_STRIPE_SANDBOX_ACCOUNT"] = "21OB2", "acct_synthetic21ob2"
    @initial_runs = StripeSandboxRun.pluck(:id)
    @requests = []
    @expired = false
  end

  teardown do
    runs = StripeSandboxRun.where.not(id: @initial_runs)
    orders = runs.pluck(:order_id).compact
    products, promotions = runs.pluck(:product_id), runs.pluck(:promotion_code_id)
    StripeSandboxNotification.where(stripe_sandbox_run_id: runs.select(:id)).delete_all
    runs.delete_all
    StripePaymentIncident.where(order_id: orders).delete_all
    PromotionReservation.where(order_id: orders).delete_all
    PromotionCodeRedemption.where(order_id: orders).delete_all
    StripeCheckoutAttempt.where(order_id: orders).order(generation: :desc).each(&:delete)
    CheckoutAttempt.where(order_id: orders).delete_all
    OrderItem.where(order_id: orders).delete_all
    Order.where(id: orders).delete_all
    Product.where(id: products).destroy_all
    PromotionCode.where(id: promotions).destroy_all
    @config.secret_key, @config.publishable_key, @config.webhook_secret = @old_config
    %w[SVL_STRIPE_SANDBOX SVL_STRIPE_SANDBOX_ACCOUNT].each { |key| @old_env.key?(key) ? ENV[key] = @old_env[key] : ENV.delete(key) }
  end

  test "environment fence refuses test production normal development live keys absent activation and missing confirmation" do
    assert_raises(CommercialCheckoutAccess::Closed) { StripeSandboxAccess.environment! }
    Rails.stub(:env, ActiveSupport::EnvironmentInquirer.new("production")) do
      assert_raises(CommercialCheckoutAccess::Closed) { StripeSandboxAccess.environment! }
    end
    Rails.stub(:env, ActiveSupport::EnvironmentInquirer.new("development")) do
      assert_raises(CommercialCheckoutAccess::Closed) { StripeSandboxAccess.environment! }
    end
    in_sandbox do
      [ "sk_live_synthetic", "", "rk_test_synthetic" ].each do |key|
        @config.secret_key = key
        assert_raises(CommercialCheckoutAccess::Closed) { StripeSandboxAccess.environment! }
      end
      @config.secret_key = "sk_test_synthetic21ob2"
      ENV.delete("SVL_STRIPE_SANDBOX")
      assert_raises(CommercialCheckoutAccess::Closed) { StripeSandboxAccess.environment! }
      ENV["SVL_STRIPE_SANDBOX"] = "21OB2"
      assert_no_difference [ "Order.count", "StripeSandboxRun.count" ] do
        assert_raises(CommercialCheckoutAccess::Closed) { StripeSandboxBench.prepare!(confirmation: "yes") }
      end
      assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckoutAccess.public! }
    end
  end

  test "local preparation uses commercial arithmetic and isolated snapshots with no SDK factory queue SMTP or Sendcloud" do
    in_sandbox do
      Stripe::StripeClient.stub(:new, ->(*) { flunk "Local preparation constructed Stripe SDK" }) do
        assert_no_difference "SolidQueue::Job.count" do
          prepare
        end
      end
      order = @bench.run.order
      assert_equal [ 3500, 100, 390, 3790 ], [ order.subtotal_cents, order.discount_cents, order.shipping_cents, order.total_cents ]
      assert_equal "EUR", order.currency
      assert order.pending?
      assert @bench.run.proven?
      assert_equal @bench.run.email, order.customer_email
      assert order.customer_email.end_with?("@example.invalid")
      assert_equal @bench.run.reference, order.order_items.sole.product_sku
      assert_equal true, order.delivery_snapshot.dig("selection", "test_data")
      assert_equal 2, order.order_items.sole.quantity
      assert_empty @bench.run.stripe_sandbox_notifications
      assert_equal 0, Order.commercial_sales.where(id: order.id).count
      assert order.promotion_reservation.held?
      assert order.stripe_checkout_attempts.sole.prepared?
      assert_equal StripeSandboxAccess::API_VERSION, order.stripe_checkout_attempts.sole.api_version
      assert_raises(ArgumentError) { OrderMailer.order_created(order).message }
      assert_raises(CommercialCheckoutAccess::Closed) { @bench.emit!(confirmation: "yes") }
      assert_empty @requests
    end
  end

  test "real SDK serializes frozen request and pinned headers before signed HTTP webhook confirms exactly once" do
    in_sandbox do
      prepare
      with_sdk_transport { assert_match %r{\Ahttps://checkout.stripe.com/}, emit }
      assert_equal [ :get, :get, :post ], @requests.map(&:first)
      method, url, body, headers = @requests.last
      assert_equal :post, method
      assert_equal "https://api.stripe.com/v1/checkout/sessions", url
      assert_equal StripeSandboxAccess::API_VERSION, headers["Stripe-Version"]
      attempt = @bench.run.order.stripe_checkout_attempts.sole
      assert_equal attempt.idempotency_key, headers["Idempotency-Key"]
      params = URI.decode_www_form(body).to_h
      assert_equal "fr", params["locale"]
      assert_equal "2", params["line_items[0][quantity]"]
      assert_equal "1700", params["line_items[0][price_data][unit_amount]"]
      assert_equal "390", params["shipping_options[0][shipping_rate_data][fixed_amount][amount]"]
      assert_equal "false", params["adaptive_pricing[enabled]"]
      assert_equal "false", params["automatic_tax[enabled]"]
      assert_equal "false", params["allow_promotion_codes"]
      assert_equal "card", params["payment_method_types[0]"]
      assert_equal "Nous avons bien reçu votre commande n°#{attempt.order_id}. Votre paiement reste à effectuer.", params["custom_text[submit][message]"]
      assert_equal attempt.order_id.to_s, params["metadata[order_id]"]
      assert_equal "1", params["metadata[payment_generation]"]
      assert_equal attempt.request_payload, Stripe::Checkout::SessionCreateParams.coerce_params(attempt.request_payload.deep_dup).to_h
      event = paid_event
      assert_difference "StripeSandboxNotification.count", 2 do
        signed_request(event)
        assert_response :ok
      end
      order = @bench.run.order.reload
      assert order.paid?
      assert order.paid_at
      assert_equal "pi_synthetic21ob2", order.stripe_payment_intent_id
      assert_equal attempt.reload.stripe_session_id, order.stripe_checkout_session_id
      assert order.promotion_reservation.reload.confirmed?
      assert attempt.reload.completed?
      assert_no_difference [ "StripeSandboxNotification.count", "PromotionCodeRedemption.count", "SolidQueue::Job.count" ] do
        signed_request(event)
        assert_response :ok
        signed_request(event.merge("id" => "evt_same_payment_second_event"))
        assert_response :ok
      end
      @bench.archive!(confirmation: "ARCHIVE #{@bench.run.reference}")
      assert @bench.run.archived_at
      assert_not @bench.run.product.reload.active?
      assert_raises(CommercialCheckoutAccess::Closed) { emit }
    end
  end

  test "wrong account or live balance stops before creating session" do
    in_sandbox do
      prepare
      @remote_account = "acct_different"
      with_sdk_transport { assert_raises(CommercialCheckoutAccess::Closed) { emit } }
      @remote_account = nil
      @remote_live = true
      with_sdk_transport { assert_raises(CommercialCheckoutAccess::Closed) { emit } }
      assert @requests.none? { |method, *| method == :post }
      assert @bench.run.order.stripe_checkout_attempts.sole.prepared?
    end
  end

  test "HTTP cannot activate ordinary commercial order or alter signed provenance and rejects live events" do
    in_sandbox do
      prepare
      with_sdk_transport { emit }
      event = paid_event
      @bench.run.update_columns(provenance: "forged")
      signed_request(event)
      assert_response :unprocessable_content
      @bench.run.seal!
      signed_request(event.merge("livemode" => true))
      assert_response :unprocessable_content
      signed_request(event.deep_merge("data" => { "object" => { "livemode" => true } }))
      assert_response :unprocessable_content
      @bench.run.update_columns(order_id: nil)
      signed_request(event)
      assert_response :unprocessable_content
      @bench.run.update_columns(order_id: event.dig("data", "object", "metadata", "order_id").to_i)
      assert @bench.run.order.reload.pending?
      assert_empty @bench.run.stripe_sandbox_notifications
    end
  end

  test "invalid signature is rejected before access and event data is filtered from Rails parameter logs" do
    in_sandbox do
      prepare
      with_sdk_transport { emit }
      post stripe_webhook_path, params: paid_event.to_json,
        headers: { "CONTENT_TYPE" => "application/json", "HTTP_STRIPE_SIGNATURE" => "invalid" }
      assert_response :bad_request
      assert @bench.run.order.reload.pending?
      filtered = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters).filter(paid_event)
      assert_equal "[FILTERED]", filtered["data"]
    end
  end

  test "timeout reuses persisted key and SDK parameters without creating a second generation" do
    in_sandbox do
      freeze_time
      prepare
      @timeout = true
      with_sdk_transport { assert_raises(StripeCheckoutRequest::Invalid) { emit } }
      attempt = @bench.run.order.stripe_checkout_attempts.sole
      assert attempt.creating?
      first = @requests.last
      @timeout = false
      with_sdk_transport { emit }
      second = @requests.last
      assert_equal first[2], second[2]
      assert_equal first[3]["Idempotency-Key"], second[3]["Idempotency-Key"]
      assert_equal 1, @bench.run.order.stripe_checkout_attempts.count
      assert attempt.reload.open?
    end
  end

  test "inconsistent session retains generation in review and blocks cancellation and new emission" do
    in_sandbox do
      prepare
      @wrong_total = true
      with_sdk_transport { assert_raises(StripeCheckoutRequest::Invalid) { emit } }
      attempt = @bench.run.order.stripe_checkout_attempts.sole
      assert attempt.review?
      assert_equal "session_mismatch", attempt.last_error_code
      with_sdk_transport { assert_raises(StripeCheckoutRequest::Invalid) { emit } }
      assert_equal 1, @requests.count { |method, *| method == :post }
      assert_raises(CommercialCheckoutAccess::Closed) { @bench.archive!(confirmation: "ARCHIVE #{@bench.run.reference}") }
    end
  end

  test "remote cancellation proof releases reservation and late signed payment records one simulated alert" do
    in_sandbox do
      prepare
      with_sdk_transport do
        emit
        @bench.cancel!(confirmation: "EXPIRE #{@bench.run.reference}")
      end
      order = @bench.run.order.reload
      assert order.cancelled?
      assert order.promotion_reservation.reload.released?
      assert order.stripe_checkout_attempts.sole.nonpayable?
      assert_equal "stripe", order.promotion_reservation.release_proof["source"]
      event = paid_event
      assert_difference "StripeSandboxNotification.count", 1 do
        signed_request(event)
        assert_response :ok
      end
      assert order.reload.cancelled?
      assert_nil order.paid_at
      assert order.promotion_reservation.reload.review?
      assert_equal "late_payment", order.stripe_payment_incidents.sole.reason
      assert_no_difference [ "StripePaymentIncident.count", "StripeSandboxNotification.count" ] do
        signed_request(event)
        assert_response :ok
      end
    end
  end

  test "webhook can beat create response on another PostgreSQL connection and second emission is locked out" do
    in_sandbox do
      prepare
      entered, release = Queue.new, Queue.new
      sessions = RecordingSessions.new
      sessions.on_create = lambda do |*|
        entered << [ Order.connection.select_value("SELECT pg_backend_pid()"), Order.connection.transaction_open? ]
        release.pop
        remote_session(@bench.run.order.stripe_checkout_attempts.sole, id: "cs_test_synthetic21ob2")
      end
      worker = Thread.new do
        Order.connection_pool.with_connection do
          PrepareStripeCheckoutSession.new(order: @bench.run.order, client: fake_client(sessions),
            sandbox: StripeSandboxAccess.for_run(@bench.run)).call
        end
      rescue StripeCheckoutRequest::Invalid => error
        error
      end
      pid, transaction = Timeout.timeout(5) { entered.pop }
      assert_not_equal pid, Order.connection.select_value("SELECT pg_backend_pid()")
      assert_equal false, transaction
      assert_raises(StripeOrderLock::Busy) do
        PrepareStripeCheckoutSession.new(order: @bench.run.order, client: fake_client(sessions),
          sandbox: StripeSandboxAccess.for_run(@bench.run)).call
      end
      signed_request(paid_event)
      assert_response :ok
      release << true
      assert worker.join(5)
      assert_equal :order_changed_during_network, worker.value.code
      assert @bench.run.order.reload.paid?
      assert @bench.run.order.promotion_reservation.reload.confirmed?
      assert_equal 1, @bench.run.order.stripe_checkout_attempts.count
      assert_equal 2, @bench.run.stripe_sandbox_notifications.count
    ensure
      release&.push(true)
      worker&.join(5)
    end
  end

  test "simulation ledger failure rolls back payment promotion and first notification then permits retry" do
    in_sandbox do
      prepare
      with_sdk_transport { emit }
      original = CommercialCheckoutNotifications.method(:enqueue)
      broken = lambda do |notification, record|
        raise "Synthetic ledger failure" if notification == :admin_order_paid
        original.call(notification, record)
      end
      assert_no_difference [ "StripeSandboxNotification.count", "PromotionCodeRedemption.count" ] do
        CommercialCheckoutNotifications.stub(:enqueue, broken) do
          assert_raises(RuntimeError) { signed_request(paid_event) }
        end
      end
      order = @bench.run.order.reload
      assert order.pending?
      assert_nil order.paid_at
      assert_nil order.stripe_payment_intent_id
      assert order.promotion_reservation.reload.held?
      assert order.stripe_checkout_attempts.sole.open?
      signed_request(paid_event)
      assert_response :ok
      assert order.reload.paid?
      assert_equal 2, @bench.run.stripe_sandbox_notifications.count
    end
  end

  test "distinct payment is retained as incident without paying twice or confirming another promotion use" do
    in_sandbox do
      prepare
      with_sdk_transport { emit }
      signed_request(paid_event)
      assert_response :ok
      event = paid_event.deep_merge("id" => "evt_distinct21ob2", "data" => { "object" => { "payment_intent" => "pi_distinct21ob2" } })
      assert_no_difference "PromotionCodeRedemption.count" do
        assert_difference "StripePaymentIncident.count", 1 do
          assert_difference "StripeSandboxNotification.count", 1 do
            signed_request(event)
            assert_response :ok
          end
        end
      end
      assert_equal "pi_synthetic21ob2", @bench.run.order.reload.stripe_payment_intent_id
      assert_equal "distinct_payment", @bench.run.order.stripe_payment_incidents.sole.reason
      assert_equal 1, @bench.run.order.stripe_checkout_attempts.count
    end
  end

  private

  # Only environment/database fences are substituted. All business services,
  # transactions, provenance, signatures, SDK encoding and HTTP controller run.
  def in_sandbox(&block)
    Rails.stub(:env, ActiveSupport::EnvironmentInquirer.new("development")) do
      StripeSandboxAccess.stub(:database_name, StripeSandboxAccess::DATABASE, &block)
    end
  end

  def prepare
    @bench = StripeSandboxBench.prepare!(confirmation: "SANDBOX acct_synthetic21ob2")
  end

  def emit
    @bench.emit!(confirmation: "CREATE #{@bench.run.reference}")
  end

  def with_sdk_transport
    transport = Object.new
    transport.define_singleton_method(:execute_request) do |*args, **options|
      @handler.call(*args, **options)
    end
    transport.instance_variable_set(:@handler, method(:sdk_response))
    Stripe::APIRequestor.stub(:default_connection_manager, transport) { yield }
  end

  def sdk_response(method, url, body: nil, headers: nil, query: nil)
    assert_not Order.connection.transaction_open?
    @requests << [ method, url, body, headers ]
    data = case URI.parse(url).path
    when "/v1/account" then { object: "account", id: @remote_account || "acct_synthetic21ob2" }
    when "/v1/balance" then { object: "balance", livemode: @remote_live || false, available: [], pending: [] }
    else
      raise Net::ReadTimeout, "Synthetic timeout" if @timeout
      @expired = true if url.end_with?("/expire")
      attempt = @bench.run.order.stripe_checkout_attempts.sole
      remote_session(attempt, object: "checkout.session", id: "cs_test_synthetic21ob2",
        status: @expired ? "expired" : "open", amount_total: @wrong_total ? 1 : attempt.total_cents).to_hash
    end
    Net::HTTPOK.new("1.1", "200", "OK").tap do |response|
      response["content-type"] = "application/json"
      response.instance_variable_set(:@read, true)
      response.body = JSON.generate(data)
    end
  end

  def paid_event
    attempt = @bench.run.order.stripe_checkout_attempts.sole
    checkout = remote_session(attempt, object: "checkout.session", id: "cs_test_synthetic21ob2",
      status: "complete", payment_status: "paid", payment_intent: "pi_synthetic21ob2").to_hash.deep_stringify_keys
    { "id" => "evt_synthetic21ob2", "type" => "checkout.session.completed", "livemode" => false, "data" => { "object" => checkout } }
  end

  def signed_request(event)
    body = event.to_json
    now = Time.current
    digest = Stripe::Webhook::Signature.compute_signature(now, body, @config.webhook_secret)
    signature = Stripe::Webhook::Signature.generate_header(now, digest)
    post stripe_webhook_path(sandbox: true, enabled: true), params: body,
      headers: { "CONTENT_TYPE" => "application/json", "HTTP_STRIPE_SIGNATURE" => signature }
  end
end
