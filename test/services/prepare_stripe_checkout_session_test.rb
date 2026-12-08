require "test_helper"
require_relative "../support/stripe_checkout_preparation_helpers"

class PrepareStripeCheckoutSessionTest < ActiveSupport::TestCase
  include StripeCheckoutPreparationHelpers
  include ActiveJob::TestHelper
  self.use_transactional_tests = false

  setup do
    @order = commercial_order
    @sessions = RecordingSessions.new
    @sessions.on_create = ->(*) { remote_session }
    @sessions.on_retrieve = ->(id, *) { remote_session(id: id) }
    @client = fake_client(@sessions)
  end

  teardown { clean_stripe_preparation_data }

  test "prepare persists canonical generation without network order changes or jobs" do
    before = @order.attributes
    assert_no_enqueued_jobs do
      attempt = stripe_service.prepare!
      assert attempt.prepared?
      assert_equal 1, attempt.generation
      assert_equal "commercial-order-#{@order.id}-generation-1", attempt.idempotency_key
      assert_equal "2026-08-26.dahlia", attempt.api_version
      assert_equal "21N-v1", attempt.builder_version
      assert_equal StripeCheckoutRequest.digest(attempt.request_payload), attempt.request_digest
      assert_equal before, @order.reload.attributes
      assert_empty @sessions.creates
      assert_empty @sessions.reads
    end
  end

  test "emission records the session with exact request and pinned API version outside SQL" do
    before = @order.attributes
    checkout = stripe_service.call
    attempt = @order.stripe_checkout_attempts.sole
    assert attempt.open?
    assert_equal checkout.id, attempt.stripe_session_id
    assert_equal attempt.request_payload, @sessions.creates.sole.first
    assert_equal({ idempotency_key: attempt.idempotency_key, stripe_version: attempt.api_version }, @sessions.creates.sole.last)
    assert_equal [ false ], @sessions.transactions
    assert_equal before, @order.reload.attributes
    assert_no_enqueued_jobs
  end

  test "timeout keeps the same generation key payload dates and version on retry after catalogue changes" do
    prepared = stripe_service.prepare!
    previous_payload = prepared.request_payload.except("locale")
    StripeCheckoutAttempt.where(id: prepared.id).update_all(request_payload: previous_payload, request_digest: StripeCheckoutRequest.digest(previous_payload))
    @sessions.on_create = ->(*) { raise Stripe::APIConnectionError, "synthetic timeout" }
    assert_stripe_invalid(:network_uncertain) { stripe_service.call }
    original = @order.stripe_checkout_attempts.sole
    assert original.creating?
    assert_nil original.stripe_session_id
    first_sent = original.first_sent_at
    @products.sole.update!(name: "Renamed", price_cents: 9999, active: false)
    @sessions.on_create = ->(*) { remote_session }
    changed_settings = stripe_settings(success_url: "https://changed.example.test/success", minimum_cents: 60, api_version: "2026-09-30.dahlia")
    assert stripe_service(settings: changed_settings).call
    assert_equal 1, @order.stripe_checkout_attempts.count
    assert_equal @sessions.creates.first, @sessions.creates.last
    assert_equal previous_payload, @sessions.creates.last.first
    assert_equal first_sent, original.reload.first_sent_at
    assert original.open?
    assert_equal [ false, false ], @sessions.transactions
  end

  test "prepared request is usable after an unsent delay because uncertainty starts at first emission" do
    attempt = stripe_service.prepare!
    travel 2.days do
      assert stripe_service.call
      assert_equal Time.current.to_i, attempt.reload.first_sent_at.to_i
    end
  end

  test "a newly verified higher payment minimum blocks emission without altering the frozen request" do
    attempt = stripe_service.prepare!
    payload = attempt.request_payload.deep_dup
    assert_stripe_invalid(:below_minimum) { stripe_service(settings: stripe_settings(minimum_cents: 8000)).call }
    assert_equal payload, attempt.reload.request_payload
    assert attempt.review?
    assert_empty @sessions.creates
    assert_equal 1, @order.stripe_checkout_attempts.count
  end

  test "uncertain creation remains retryable before 23 hours and blocks after that without a new key" do
    @sessions.on_create = ->(*) { raise Stripe::APIConnectionError, "synthetic timeout" }
    assert_stripe_invalid(:network_uncertain) { stripe_service.call }
    travel 22.hours + 59.minutes do
      @sessions.on_create = ->(*) { remote_session }
      assert stripe_service.call
    end
    another = commercial_order
    @order = another
    @sessions.on_create = ->(*) { raise Stripe::APIConnectionError, "synthetic timeout" }
    assert_stripe_invalid(:network_uncertain) { stripe_service.call }
    attempts = @sessions.creates.size
    travel 23.hours + 1.second do
      assert_stripe_invalid(:uncertain_creation_too_old) { stripe_service.call }
    end
    assert_equal attempts, @sessions.creates.size
    assert @order.stripe_checkout_attempts.sole.review?
    assert_equal 1, @order.stripe_checkout_attempts.count
  end

  test "known open session is freshly verified even after 23 hours and never recreated" do
    first = stripe_service.call
    travel 2.days do
      assert_equal first.id, stripe_service.call.id
    end
    assert_equal 1, @sessions.creates.size
    assert_equal 1, @sessions.reads.size
  end

  test "a still payable previous generation is returned without creating a successor" do
    first = stripe_service.call
    assert_equal first.id, stripe_service.call.id
    assert_equal 1, stripe_service.prepare!.generation
    assert_equal 1, @order.stripe_checkout_attempts.count
    assert_equal 1, @sessions.creates.size
  end

  test "expired unpaid session with absent intent permits exactly one successor and preserves the frozen contract" do
    stripe_service.call
    previous = @order.stripe_checkout_attempts.sole
    previous_payload = previous.request_payload.except("locale")
    StripeCheckoutAttempt.where(id: previous.id).update_all(request_payload: previous_payload, request_digest: StripeCheckoutRequest.digest(previous_payload))
    @sessions.on_retrieve = ->(id, *) { remote_session(previous, id: id, status: "expired") }
    @products.sole.update!(name: "Changed", price_cents: 1)
    checkout = stripe_service(settings: stripe_settings(cancel_url: "https://changed.example.test/cancel")).call
    assert_equal 2, @order.stripe_checkout_attempts.count
    assert previous.reload.nonpayable?
    assert_equal "expired", previous.nonpayment_proof.fetch("checkout_status")
    current = @order.stripe_checkout_attempts.order(:generation).last
    assert_equal previous.id, current.previous_attempt_id
    assert_equal 2, current.generation
    assert_equal checkout.id, current.stripe_session_id
    assert_not_equal previous.idempotency_key, current.idempotency_key
    assert_not_equal previous.request_digest, current.request_digest
    assert_equal previous_payload, previous.request_payload
    assert_equal "fr", current.request_payload.fetch("locale")
    assert_equal previous_payload.except("metadata", "payment_intent_data"), current.request_payload.except("metadata", "payment_intent_data", "locale")
    assert_equal previous.api_version, current.api_version
    assert_equal [ false, false, false ], @sessions.transactions
  end

  test "a cancelled PaymentIntent is freshly retrieved before generation replacement" do
    stripe_service.call
    previous = @order.stripe_checkout_attempts.sole
    @sessions.on_retrieve = ->(id, *) { remote_session(previous, id: id, status: "expired", payment_intent: "pi_previous") }
    test = self
    intents = Object.new
    intents.define_singleton_method(:retrieve) do |id, _params, options|
      test.assert_equal "pi_previous", id
      test.assert_equal false, Order.connection.transaction_open?
      test.assert_equal previous.api_version, options.fetch(:stripe_version)
      Stripe::StripeObject.construct_from(id: id, status: "canceled")
    end
    assert stripe_service(client: fake_client(@sessions, intents: intents)).call
    assert_equal "canceled", previous.reload.nonpayment_proof.fetch("payment_intent_status")
  end

  test "expired checkout with a processing intent remains blocking and requires reconciliation" do
    stripe_service.call
    previous = @order.stripe_checkout_attempts.sole
    @sessions.on_retrieve = ->(id, *) { remote_session(previous, id: id, status: "expired", payment_intent: "pi_pending") }
    intents = Object.new
    intents.define_singleton_method(:retrieve) { |*| Stripe::StripeObject.construct_from(id: "pi_pending", status: "processing") }
    assert_stripe_invalid(:payment_uncertain) { stripe_service(client: fake_client(@sessions, intents: intents)).call }
    assert previous.reload.review?
    assert_equal 1, @sessions.creates.size
    assert_equal 1, @order.stripe_checkout_attempts.count
  end

  test "paid complete or contradictory expired sessions never authorize a new generation" do
    stripe_service.call
    attempt = @order.stripe_checkout_attempts.sole
    @sessions.on_retrieve = ->(id, *) { remote_session(attempt, id: id, status: "complete", payment_status: "paid") }
    assert_stripe_invalid(:payment_pending_reconciliation) { stripe_service.call }
    assert attempt.reload.review?
    assert_equal 1, @sessions.creates.size
    assert @order.reload.pending?
    assert_nil @order.paid_at
  end

  test "identity currency amount metadata reference and mode mismatches block reuse" do
    overrides = [ { id: "cs_unknown" }, { currency: "usd" }, { amount_total: 1 }, { amount_total: "7900" },
      { mode: "setup" }, { metadata: {} }, { client_reference_id: "other" }, { livemode: true } ]
    overrides.each do |override|
      @order = commercial_order
      stripe_service.call
      attempt = @order.stripe_checkout_attempts.sole
      @sessions.on_retrieve = ->(*) { remote_session(attempt, **override) }
      assert_stripe_invalid(:session_mismatch) { stripe_service.call }
      assert attempt.reload.review?, override.inspect
      assert_equal 1, @order.stripe_checkout_attempts.count
    end
  end

  test "unknown creation response blocks retry and retains the uncertain generation" do
    @sessions.on_create = ->(*) { remote_session(amount_total: 1) }
    assert_stripe_invalid(:session_mismatch) { stripe_service.call }
    attempt = @order.stripe_checkout_attempts.sole
    assert attempt.review?
    assert_nil attempt.stripe_session_id
    assert_stripe_invalid(:reconciliation_required) { stripe_service.call }
    assert_equal 1, @sessions.creates.size
  end

  test "session already attributed to another generation is rejected" do
    stripe_service.call
    previous = @order.stripe_checkout_attempts.sole
    @sessions.on_retrieve = ->(id, *) { remote_session(previous, id: id, status: "expired") }
    @sessions.on_create = ->(*) { remote_session(id: previous.stripe_session_id) }
    assert_stripe_invalid(:session_already_known) { stripe_service.call }
    assert_equal 2, @order.stripe_checkout_attempts.count
    assert @order.stripe_checkout_attempts.order(:generation).last.review?
  end

  test "altered payload fails its checksum before any network emission" do
    attempt = stripe_service.prepare!
    payload = attempt.request_payload.deep_dup
    payload.fetch("line_items").first["quantity"] = 1
    StripeCheckoutAttempt.where(id: attempt.id).update_all(request_payload: payload)
    assert_stripe_invalid(:request_mismatch) { stripe_service.call }
    assert_empty @sessions.creates
    assert attempt.reload.review?
  end

  test "changed order contract fails before network and cannot be silently repriced" do
    attempt = stripe_service.prepare!
    Order.where(id: @order.id).update_all(quote_digest: "a" * 64)
    assert_stripe_invalid(:request_mismatch) { stripe_service.call }
    assert attempt.reload.review?
    assert_empty @sessions.creates
  end

  test "exact total is independently checked before emission even with a recomputed payload checksum" do
    attempt = stripe_service.prepare!
    payload = attempt.request_payload.deep_dup
    payload.fetch("line_items").first.fetch("price_data")["unit_amount"] = 1
    StripeCheckoutAttempt.where(id: attempt.id).update_all(request_payload: payload, request_digest: StripeCheckoutRequest.digest(payload))
    assert_stripe_invalid(:total_mismatch) { stripe_service.call }
    assert_empty @sessions.creates
    assert attempt.reload.review?
  end

  test "a mismatched canceled intent identity cannot prove nonpayability" do
    stripe_service.call
    previous = @order.stripe_checkout_attempts.sole
    @sessions.on_retrieve = ->(id, *) { remote_session(previous, id: id, status: "expired", payment_intent: "pi_expected") }
    intents = Object.new
    intents.define_singleton_method(:retrieve) { |*| Stripe::StripeObject.construct_from(id: "pi_other", status: "canceled") }
    assert_stripe_invalid(:payment_uncertain) { stripe_service(client: fake_client(@sessions, intents: intents)).call }
    assert previous.reload.review?
    assert_equal 1, @sessions.creates.size
  end

  test "a failed local session save after remote success keeps the same uncertain generation for retry" do
    Order.connection.execute(<<~SQL)
      CREATE FUNCTION pg_temp.reject_checkout_session_save() RETURNS trigger LANGUAGE plpgsql AS $$
      BEGIN
        IF NEW.status = 'open' THEN RAISE EXCEPTION 'synthetic session save failure'; END IF;
        RETURN NEW;
      END; $$;
      CREATE TRIGGER reject_session_save BEFORE UPDATE ON stripe_checkout_attempts
      FOR EACH ROW EXECUTE FUNCTION pg_temp.reject_checkout_session_save();
    SQL
    begin
      assert_raises(ActiveRecord::StatementInvalid) { stripe_service.call }
    ensure
      Order.connection.execute("DROP TRIGGER reject_session_save ON stripe_checkout_attempts")
    end
    attempt = @order.stripe_checkout_attempts.sole
    assert attempt.creating?
    assert_nil attempt.stripe_session_id
    assert stripe_service.call
    assert_equal 1, @order.stripe_checkout_attempts.count
    assert_equal @sessions.creates.first, @sessions.creates.last
  end

  test "generation replacement rolls back its proof and status if successor insertion fails" do
    stripe_service.call
    previous = @order.stripe_checkout_attempts.sole
    @sessions.on_retrieve = ->(id, *) { remote_session(previous, id: id, status: "expired") }
    StripeCheckoutAttempt.stub(:create!, ->(*) { raise "synthetic insert failure" }) do
      assert_raises(RuntimeError) { stripe_service.call }
    end
    assert previous.reload.open?
    assert_nil previous.nonpayment_proof
    assert_equal 1, @order.stripe_checkout_attempts.count
    assert_equal 1, @sessions.creates.size
  end

  test "uncertain retrieve never frees capacity or changes the key" do
    stripe_service.call
    previous = @order.stripe_checkout_attempts.sole
    @sessions.on_retrieve = ->(*) { raise Stripe::APIConnectionError, "synthetic read failure" }
    assert_stripe_invalid(:network_uncertain) { stripe_service.call }
    assert previous.reload.open?
    assert_nil previous.nonpayment_proof
    assert_equal 1, @sessions.creates.size
  end

  test "real emission is disabled without an injected test client or outside test environment" do
    assert_stripe_invalid(:preparatory_only) { stripe_service(client: nil).call }
    Rails.stub(:env, ActiveSupport::StringInquirer.new("development")) do
      assert_stripe_invalid(:preparatory_only) { stripe_service.call }
    end
    assert_equal 0, @order.stripe_checkout_attempts.count
  end

  test "external transaction is refused before even preparing a request" do
    Order.transaction do
      assert_stripe_invalid(:sql_transaction_forbidden) { stripe_service.call }
      assert_stripe_invalid(:sql_transaction_forbidden) { stripe_service.prepare! }
    end
    assert_equal 0, @order.stripe_checkout_attempts.count
  end

  test "legacy orders and existing untracked payment states are not adopted" do
    assert_stripe_invalid(:legacy_contract) { stripe_service(orders(:guest)).prepare! }
    [ { stripe_checkout_session_id: "cs_legacy" }, { stripe_payment_intent_id: "pi_legacy" },
      { stripe_checkout_creation_pending: true }, { stripe_checkout_creation_started_at: Time.current } ].each do |attributes|
      order = commercial_order
      order.update!(attributes)
      assert_stripe_invalid(:legacy_payment_requires_reconciliation) { stripe_service(order).prepare! }
      assert_equal 0, order.stripe_checkout_attempts.count
    end
  end
end
