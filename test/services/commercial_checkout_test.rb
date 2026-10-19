require "test_helper"
require "minitest/mock"
require_relative "../support/commercial_checkout_helpers"

class CommercialCheckoutTest < ActiveSupport::TestCase
  include CommercialCheckoutHelpers
  self.use_transactional_tests = false

  setup { setup_commercial_checkout }
  teardown { cleanup_commercial_checkout }

  test "guest checkout persists snapshots emits simulated Stripe and confirms payment once" do
    @order = quote_and_create
    assert_nil @order.user_id
    assert_equal "guest@example.test", @order.customer_email
    assert_equal [ 3500, 0, 390, 3890 ], @order.attributes.values_at("subtotal_cents", "discount_cents", "shipping_cents", "total_cents")
    assert_equal "000042", @order.delivery_snapshot.dig("selection", "service", "reference")
    assert @order.delivery_snapshot["checked_at"]
    assert_equal 2, SolidQueue::Job.where.not(id: @initial_jobs).count
    checkout.pay!
    assert_equal [ false ], @sessions.transactions
    assert_equal 3890, @order.stripe_checkout_attempts.sole.total_cents
    webhook
    assert @order.reload.paid?
    assert @order.paid_at
    assert_no_difference "SolidQueue::Job.count" do
      webhook
      event = paid_event
      event["id"] = "evt_repeat_other_id"
      webhook(event)
    end
    assert_equal 4, SolidQueue::Job.where.not(id: @initial_jobs).count
  end

  test "promotion reservation is atomically confirmed from its frozen terms" do
    @order = quote_and_create(promotion: true)
    assert_equal 100, @order.discount_cents
    assert @order.promotion_reservation.held?
    checkout.pay!
    @promotion.update!(active: false, fixed_amount_cents: 200)
    webhook
    assert @order.reload.paid?
    assert @order.promotion_reservation.reload.confirmed?
    assert_equal 100, @promotion.redemptions.sole.discount_cents
    assert_no_difference [ "PromotionCodeRedemption.count", "SolidQueue::Job.count" ] do
      webhook
    end
  end

  test "a once per customer code includes outstanding holds" do
    @promotion.update!(max_uses: nil)
    quote_and_create(promotion: true)
    other = new_browser
    error = assert_raises(CalculateCommercialCheckout::Invalid) do
      checkout(other).quote!(request: @request, token: token(other), promotion_code: @promotion.code)
    end
    assert_equal :already_used, error.code
    assert_equal 1, @promotion.reservations.count
  end

  test "replay returns the owned frozen order without any provider or cart revalidation" do
    @order = quote_and_create(promotion: true)
    @product.update!(active: false, name: "Nouveau nom", price_cents: 1900)
    @browser[:cart] = {}
    @relay.failure = Timeout::Error.new("provider unavailable")
    assert_no_difference [ "Order.count", "PromotionReservation.count", "SolidQueue::Job.count" ] do
      result = checkout.create!(quote_digest: "ignored replay", request: nil, token: nil)
      assert_equal @order.id, result.id
    end
    assert_equal "Produit fictif 21O-A", @order.order_items.sole.product_name
    assert_equal 1750, @order.order_items.sole.unit_price_cents
  end

  test "another session cannot claim an attempt or emit its payment" do
    @order = quote_and_create
    other = new_browser
    other[:checkout_cart_token] = @browser[:checkout_cart_token]
    assert_raises(CheckoutAttempt::Invalid) { checkout(other).prepare! }
    assert_empty @sessions.creates
  end

  test "cart price and availability changes require a new quote without partial writes" do
    selection = token
    quote = checkout.quote!(request: @request, token: selection)
    original = @browser[:cart].dup
    [ -> { @browser[:cart][@product.id.to_s] = 3 },
      -> { @product.update!(price_cents: 1800) },
      -> { @product.update!(active: false) } ].each do |change|
      change.call
      assert_no_difference [ "Order.count", "OrderItem.count", "PromotionReservation.count", "SolidQueue::Job.count" ] do
        assert_raises(CommercialCheckout::Invalid, Delivery::Preparation::Error) do
          checkout.create!(quote_digest: quote.quote_digest, request: @request, token: selection)
        end
      end
      @browser[:cart] = original.dup
      @product.update!(price_cents: 1750, active: true)
    end
  end

  test "expired quote unknown digest and changed customer email are refused" do
    selection = token
    quote = checkout.quote!(request: @request, token: selection)
    assert_raises(CommercialCheckout::Invalid) { checkout.create!(quote_digest: "forged", request: @request, token: selection) }
    assert_raises(CommercialCheckout::Invalid) { checkout(email: "other@example.test").create!(quote_digest: quote.quote_digest, request: @request, token: selection) }
    travel 11.minutes do
      selection = token
      assert_raises(CommercialCheckout::Invalid) { checkout.create!(quote_digest: quote.quote_digest, request: @request, token: selection) }
    end
    assert_nil CheckoutAttempt.find_by!(token: @browser[:checkout_cart_token]).order_id
  end

  test "relay shipping threshold is applied after promotion and home remains simulation only" do
    @promotion.update!(max_uses: nil, once_per_customer: false)
    @product.update!(price_cents: 3000)
    assert_equal 0, quote_and_create.shipping_cents
    @product.update!(price_cents: 3050)
    @browser = new_browser
    @order = quote_and_create(promotion: true)
    assert_equal 6000, @order.total_cents
    assert_equal 0, @order.shipping_cents
    @product.update!(price_cents: 3000)
    @browser = new_browser
    @order = quote_and_create(promotion: true)
    assert_equal 390, @order.shipping_cents
    assert_equal 6290, @order.total_cents
    @browser = new_browser
    @request.mode = "home"
    @order = quote_and_create
    assert_equal 890, @order.shipping_cents
    assert @order.delivery_snapshot.dig("selection", "test_data")
    assert_equal false, @order.delivery_snapshot.dig("selection", "commercial_checkout_enabled")
  end

  test "relay unavailable after search prevents quote confirmation" do
    selection = token
    quote = checkout.quote!(request: @request, token: selection)
    @relay.overrides["available"] = false
    assert_no_difference "Order.count" do
      error = assert_raises(Delivery::Preparation::Error) { checkout.create!(quote_digest: quote.quote_digest, request: @request, token: selection) }
      assert_equal :service_unavailable, error.code
    end
  end

  test "profile validation exact basket and configured connection are mandatory" do
    assert_raises(Delivery::Preparation::Error) { parcel_registry(validation_state: "provisional") }
    assert_raises(Delivery::Preparation::Error) { parcel_registry(diagnostics_only: true) }
    selection = token
    assert_raises(Delivery::Preparation::Error) do
      checkout(parcels: Delivery::CartParcelProfiles.new).quote!(request: @request, token: selection)
    end
    assert_raises(Delivery::Preparation::Error) do
      checkout(delivery_factory: ->(*) { Delivery::Preparation.build }).quote!(request: @request, token: selection)
    end
    assert_empty @sessions.creates
  end

  test "delivery evidence expiring while waiting for SQL must be rechecked" do
    selection = token
    quote = checkout.quote!(request: @request, token: selection)
    old_selection = @preparation.select(@request, token: selection, owner: CheckoutAttempt.session_digest(@browser))
    travel 2.minutes do
      @preparation.stub(:select, old_selection) do
        assert_raises(CommercialCheckout::Invalid) { checkout.create!(quote_digest: quote.quote_digest, request: @request, token: selection) }
      end
    end
  end

  test "Stripe timeout recovers with unchanged generation key and request" do
    @order = quote_and_create(promotion: true)
    @sessions.on_create = ->(*) { raise Stripe::APIConnectionError, "Synthetic timeout" }
    assert_stripe_invalid(:network_uncertain) { checkout.pay! }
    attempt = @order.stripe_checkout_attempts.sole
    assert attempt.creating?
    assert @order.promotion_reservation.held?
    @sessions.on_create = ->(*) { remote_session(attempt) }
    checkout.pay!
    assert_equal @sessions.creates.first, @sessions.creates.last
    assert_equal 1, @order.stripe_checkout_attempts.count
    assert @sessions.transactions.none?
  end

  test "unknown Stripe session blocks succession and cancellation retains promotion capacity" do
    @order = quote_and_create(promotion: true)
    checkout.pay!
    @sessions.on_retrieve = ->(*) { remote_session(id: "cs_unknown") }
    assert_stripe_invalid(:session_mismatch) { checkout.pay! }
    assert_raises(CommercialCheckoutCancellation::Uncertain) { checkout.cancel! }
    assert @order.reload.pending?
    assert @order.promotion_reservation.reload.review?
    assert_equal 1, @sessions.creates.size
  end

  test "webhook before saving session establishes the signed generation durably" do
    @order = quote_and_create(promotion: true)
    @sessions.on_create = lambda do |*|
      assert_nil @order.stripe_checkout_attempts.sole.stripe_session_id
      webhook
      remote_session
    end
    assert_stripe_invalid(:order_changed_during_network) { checkout.pay! }
    assert @order.reload.paid?
    assert @order.promotion_reservation.reload.confirmed?
    assert_equal 1, @promotion.redemptions.count
    assert_equal 1, @order.stripe_checkout_attempts.count
    assert_no_difference "SolidQueue::Job.count" do
      webhook
    end
  end

  test "different encashments are incidents even after paid and alerts distinguish intents" do
    @order = quote_and_create(promotion: true)
    checkout.pay!
    webhook
    event = paid_event(payment_intent: "pi_distinct")
    event["id"] = "evt_second_payment"
    assert_difference [ "StripePaymentIncident.count", "SolidQueue::Job.count" ], 1 do
      webhook(event)
    end
    assert_equal "distinct_payment", @order.stripe_payment_incidents.sole.reason
    assert_no_difference [ "StripePaymentIncident.count", "SolidQueue::Job.count" ] do
      webhook(event)
    end
    event["id"] = "evt_second_payment_again"
    assert_no_difference "SolidQueue::Job.count" do
      assert_difference "StripePaymentIncident.count", 1 do
        webhook(event)
      end
    end
    assert_equal 1, @promotion.redemptions.count
    assert @order.promotion_reservation.reload.confirmed?
  end

  test "amount mismatch is preserved without marking paid or consuming promotion" do
    @order = quote_and_create(promotion: true)
    checkout.pay!
    assert_difference "StripePaymentIncident.count", 1 do
      webhook(paid_event(amount_total: @order.total_cents + 1))
    end
    assert @order.reload.pending?
    assert_nil @order.paid_at
    assert @order.promotion_reservation.reload.review?
    assert_equal "amount_or_currency_mismatch", @order.stripe_payment_incidents.sole.reason
    assert_empty @promotion.redemptions
  end

  test "commercial webhook identities environment and emission marker are mandatory" do
    @order = quote_and_create(promotion: true)
    checkout.prepare!
    assert_raises(ProcessStripeWebhook::InvalidEvent) { webhook }
    checkout.pay!
    [ { id: "cs_unknown" }, { client_reference_id: "another-order" }, { livemode: true },
      { status: "open" }, { metadata: paid_event.dig("data", "object", "metadata").merge("quote_digest" => "forged") } ].each do |overrides|
      assert_no_difference [ "StripePaymentIncident.count", "PromotionCodeRedemption.count", "SolidQueue::Job.count" ] do
        assert_raises(ProcessStripeWebhook::InvalidEvent) { webhook(paid_event(**overrides)) }
      end
    end
    event = paid_event
    event["livemode"] = true
    assert_raises(ProcessStripeWebhook::InvalidEvent) { webhook(event) }
    assert @order.reload.pending?
    assert_nil @order.paid_at
    assert @order.promotion_reservation.reload.held?
    assert @order.stripe_checkout_attempts.sole.open?
  end

  test "failure confirming promotion rolls back payment generation consumption and jobs then retries" do
    @order = quote_and_create(promotion: true)
    checkout.pay!
    failing = Object.new
    def failing.confirm!(**)
      raise PromotionReservations::Invalid, :ledger_mismatch
    end
    assert_no_difference [ "PromotionCodeRedemption.count", "SolidQueue::Job.count" ] do
      PromotionReservations.stub(:new, failing) do
        assert_raises(PromotionReservations::Invalid) { webhook }
      end
    end
    assert @order.reload.pending?
    assert_nil @order.paid_at
    assert @order.stripe_checkout_attempts.sole.open?
    webhook
    assert @order.reload.paid?
  end

  test "notification failure rolls back confirmation and retries without duplicate emails" do
    @order = quote_and_create(promotion: true)
    checkout.pay!
    assert_no_difference [ "SolidQueue::Job.count", "PromotionCodeRedemption.count" ] do
      OrderMailer.stub(:admin_order_paid, ->(*) { broken_delivery }) do
        assert_raises(RuntimeError) { webhook }
      end
    end
    assert @order.reload.pending?
    assert @order.promotion_reservation.reload.held?
    webhook
    assert @order.reload.paid?
  end

  test "failed order notification leaves no order reservation items or consumed attempt" do
    selection = token
    quote = checkout.quote!(request: @request, token: selection, promotion_code: @promotion.code)
    assert_no_difference [ "Order.count", "OrderItem.count", "PromotionReservation.count", "SolidQueue::Job.count" ] do
      OrderMailer.stub(:new_order, ->(*) { broken_delivery }) do
        assert_raises(RuntimeError) do
          checkout.create!(quote_digest: quote.quote_digest, request: @request, token: selection, promotion_code: @promotion.code)
        end
      end
    end
    assert_nil CheckoutAttempt.find_by!(token: @browser[:checkout_cart_token]).order_id
    order = checkout.create!(quote_digest: quote.quote_digest, request: @request, token: selection, promotion_code: @promotion.code)
    assert order.persisted?
  end

  test "proven expiry cancels and releases atomically then late payment retains cancelled and reviews quota" do
    @order = quote_and_create(promotion: true)
    checkout.pay!
    assert checkout.cancel!
    assert_equal 1, @sessions.expirations.size
    assert @order.reload.cancelled?
    assert @order.promotion_reservation.reload.released?
    assert_equal "stripe", @order.promotion_reservation.release_proof["source"]
    assert_no_difference "SolidQueue::Job.count" do
      assert_equal false, checkout.cancel!
    end
    webhook
    assert @order.reload.cancelled?
    assert_nil @order.paid_at
    assert @order.promotion_reservation.reload.review?
    assert_equal "late_payment", @order.stripe_payment_incidents.sole.reason
    assert @order.promotion_reservation.released_at
  end

  test "never emitted order cancels without Stripe while uncertain creation never frees quota" do
    @order = quote_and_create(promotion: true)
    checkout.prepare!
    assert checkout.cancel!
    assert_empty @sessions.reads
    assert_equal "no_checkout", @order.promotion_reservation.reload.release_proof["source"]
    @promotion.update!(max_uses: nil, once_per_customer: false)
    @browser = new_browser
    @order = quote_and_create(promotion: true)
    @sessions.on_create = ->(*) { raise Stripe::APIConnectionError, "Synthetic timeout" }
    assert_stripe_invalid(:network_uncertain) { checkout.pay! }
    assert_raises(CommercialCheckoutCancellation::Uncertain) { checkout.cancel! }
    assert @order.reload.pending?
    assert @order.promotion_reservation.reload.review?
  end

  test "cancellation mail failure rolls back release and can safely retry after remote expiry" do
    @order = quote_and_create(promotion: true)
    checkout.pay!
    assert_no_difference "SolidQueue::Job.count" do
      OrderMailer.stub(:order_cancelled, ->(*) { broken_delivery }) do
        assert_raises(RuntimeError) { checkout.cancel! }
      end
    end
    assert @order.reload.pending?
    assert @order.promotion_reservation.reload.held?
    assert @order.stripe_checkout_attempts.sole.open?
    assert checkout.cancel!
    assert @order.reload.cancelled?
  end

  test "older generation paid after successor exists is retained as an incident" do
    @order = quote_and_create(promotion: true)
    checkout.pay!
    previous = @order.stripe_checkout_attempts.sole
    @sessions.expired = true
    checkout.pay!
    assert_equal 2, @order.stripe_checkout_attempts.count
    webhook(paid_event(previous))
    assert @order.reload.pending?
    assert previous.reload.nonpayable?
    assert_equal "previous_generation_payment", @order.stripe_payment_incidents.sole.reason
    assert @order.promotion_reservation.reload.review?
  end

  test "two known Stripe generations reporting distinct payments preserve one consumption and an anomaly" do
    @order = quote_and_create(promotion: true)
    checkout.pay!
    previous = @order.stripe_checkout_attempts.sole
    @sessions.expired = true
    checkout.pay!
    webhook
    assert @order.reload.paid?
    assert_difference [ "StripePaymentIncident.count", "SolidQueue::Job.count" ], 1 do
      webhook(paid_event(previous))
    end
    assert_equal "distinct_payment", @order.stripe_payment_incidents.sole.reason
    assert_equal 1, @promotion.redemptions.count
    assert @order.promotion_reservation.reload.confirmed?
    assert previous.reload.nonpayable?
  end

  test "an unverified remote session cannot even be expired during cancellation" do
    @order = quote_and_create(promotion: true)
    checkout.pay!
    @sessions.on_retrieve = ->(*) { remote_session(id: "cs_wrong") }
    assert_raises(CommercialCheckoutCancellation::Uncertain) { checkout.cancel! }
    assert_empty @sessions.expirations
    assert @order.reload.pending?
    assert @order.promotion_reservation.reload.review?
  end

  test "incident insertion or alert failure never acknowledges a lost financial observation" do
    @order = quote_and_create(promotion: true)
    checkout.pay!
    checkout.cancel!
    assert_no_difference [ "StripePaymentIncident.count", "SolidQueue::Job.count" ] do
      OrderMailer.stub(:payment_review_required, ->(*) { broken_delivery }) do
        assert_raises(RuntimeError) { webhook }
      end
    end
    assert @order.promotion_reservation.reload.released?
    StripePaymentIncident.stub(:new, ->(*) { raise "Synthetic incident insert failure" }) do
      assert_raises(RuntimeError) { webhook }
    end
    assert_empty @order.stripe_payment_incidents
    webhook
    assert @order.payment_review_required?
    assert @order.promotion_reservation.reload.review?
  end

  test "commercial public and historical entry points fail closed before any real provider" do
    @order = quote_and_create
    assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckoutAccess.public! }
    assert_raises(CommercialCheckoutAccess::Closed) { OrderWorkflow.new(@order).mark_paid! }
    assert_raises(OrderWorkflow::InvalidTransition) { OrderWorkflow.new(@order).cancel! }
    assert_raises(ExpireOrderCheckout::Unavailable) { ExpireOrderCheckout.new(@order).call }
    Stripe::StripeClient.stub(:new, ->(*) { flunk "Real Stripe factory must never run" }) do
      assert_raises(CreateStripeCheckoutSession::Unavailable) do
        CreateStripeCheckoutSession.new(order: @order, success_url: "https://example.test", cancel_url: "https://example.test").call
      end
      checkout.pay!
    end
    assert_raises(ProcessStripeWebhook::InvalidEvent) { ProcessStripeWebhook.new(paid_event).call }
    Rails.stub(:env, ActiveSupport::EnvironmentInquirer.new("production")) do
      assert_raises(CommercialCheckoutAccess::Closed) { checkout.prepare! }
      assert_raises(CommercialCheckoutAccess::Closed) { webhook }
      assert_raises(CommercialCheckoutAccess::Closed) { PrepareStripeCheckoutSession.new(order: @order).prepare! }
    end
    assert @order.reload.pending?
    assert_equal 1, @sessions.creates.size
  end
end
