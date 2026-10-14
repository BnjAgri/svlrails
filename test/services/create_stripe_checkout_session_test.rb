require "test_helper"
require_relative "../support/stripe_stub"

class CreateStripeCheckoutSessionTest < ActiveSupport::TestCase
  include StripeStub

  setup do
    @order = orders(:guest)
    @product = Product.create!(name: "Sample", slug: "sample", price_cents: 9900)
    @order.order_items.create!(product: @product, quantity: 2, unit_price_cents: 1200)
    @order.update!(subtotal_cents: 2400, total_cents: 2400)
    @old_secret = Rails.application.config.x.stripe.secret_key
    Rails.application.config.x.stripe.secret_key = "sk_test_stub"
  end

  teardown do
    Rails.application.config.x.stripe.secret_key = @old_secret
  end

  test "creates EUR checkout from stored prices and quantities with metadata and idempotency" do
    sessions = Minitest::Mock.new
    sessions.expect(:create, stripe_session) do |params, options|
      assert_equal "payment", params[:mode]
      assert_equal({ order_id: @order.id.to_s }, params[:metadata])
      assert_equal params[:metadata], params[:payment_intent_data][:metadata]
      assert_equal @order.customer_email, params[:customer_email]
      assert_equal @order.id.to_s, params[:client_reference_id]
      assert_equal [ { quantity: 2, price_data: { currency: "eur", unit_amount: 1200,
        product_data: { name: "Sample" } } } ], params[:line_items]
      assert_equal "https://example.com/success", params[:success_url]
      assert_equal "https://example.com/cancel", params[:cancel_url]
      assert_equal "order-#{@order.id}-checkout-initial", options[:idempotency_key]
      true
    end
    with_stripe_sessions(sessions) { assert_equal "cs_test_order", service.call.id }
    sessions.verify
    assert_equal "cs_test_order", @order.reload.stripe_checkout_session_id
    assert @order.pending?
    assert_nil @order.paid_at
  end

  test "non-pending orders cannot create a session" do
    %i[paid sent done cancelled].each do |status|
      @order.update!(status: status)
      with_stripe_sessions(Minitest::Mock.new) do
        assert_raises(CreateStripeCheckoutSession::Unavailable) { service.call }
      end
    end
  end

  test "reuses an existing open session" do
    @order.update!(stripe_checkout_session_id: "cs_existing")
    sessions = Minitest::Mock.new
    sessions.expect(:retrieve, stripe_session(id: "cs_existing"), [ "cs_existing" ])
    with_stripe_sessions(sessions) { assert_equal "cs_existing", service.call.id }
    sessions.verify
  end

  test "completed session does not create another payment even while order is pending" do
    @order.update!(stripe_checkout_session_id: "cs_existing")
    sessions = Minitest::Mock.new
    sessions.expect(:retrieve, stripe_session(status: "complete"), [ "cs_existing" ])
    with_stripe_sessions(sessions) do
      assert_raises(CreateStripeCheckoutSession::Unavailable) { service.call }
    end
    sessions.verify
    assert @order.reload.pending?
    assert_nil @order.paid_at
  end

  test "expired session can be replaced with a new idempotency key" do
    @order.update!(stripe_checkout_session_id: "cs_existing")
    sessions = Minitest::Mock.new
    2.times { sessions.expect(:retrieve, stripe_session(id: "cs_existing", status: "expired"), [ "cs_existing" ]) }
    sessions.expect(:create, stripe_session) do |_params, options|
      assert_equal "order-#{@order.id}-checkout-cs_existing", options[:idempotency_key]
      true
    end
    with_stripe_sessions(sessions) { service.call }
    sessions.verify
    assert_equal "cs_test_order", @order.reload.stripe_checkout_session_id
  end

  test "API failure does not change order payment fields" do
    sessions = Object.new
    def sessions.create(*)
      raise Stripe::APIConnectionError, "Connection failed"
    end
    with_stripe_sessions(sessions) { assert_raises(Stripe::APIConnectionError) { service.call } }
    assert_nil @order.reload.stripe_checkout_session_id
    assert @order.stripe_checkout_creation_pending?
    assert @order.pending?
    assert_nil @order.paid_at
  end

  test "missing configuration fails clearly" do
    Rails.application.config.x.stripe.secret_key = nil
    assert_raises(CreateStripeCheckoutSession::Unavailable) { service.call }
  end

  test "inconsistent totals and orders without items cannot create sessions" do
    @order.update!(total_cents: 1)
    with_stripe_sessions(Minitest::Mock.new) do
      assert_raises(CreateStripeCheckoutSession::Unavailable) { service.call }
      @order.order_items.destroy_all
      @order.update!(subtotal_cents: 0, total_cents: 0)
      assert_raises(CreateStripeCheckoutSession::Unavailable) { service.call }
    end
  end

  test "retry recovers an uncertain creation with the same idempotency key" do
    @order.update!(stripe_checkout_creation_pending: true, stripe_checkout_creation_started_at: Time.current)
    sessions = Minitest::Mock.new
    sessions.expect(:create, stripe_session) do |_params, options|
      assert_equal "order-#{@order.id}-checkout-initial", options[:idempotency_key]
      true
    end
    with_stripe_sessions(sessions) { service.call }
    sessions.verify
    assert_not @order.reload.stripe_checkout_creation_pending?
    assert_equal "cs_test_order", @order.stripe_checkout_session_id
  end

  test "uncertain creation older than the safe idempotency window requires manual reconciliation" do
    @order.update!(stripe_checkout_creation_pending: true, stripe_checkout_creation_started_at: 24.hours.ago)
    with_stripe_sessions(Minitest::Mock.new) do
      assert_raises(CreateStripeCheckoutSession::Unavailable) { service.call }
    end
    assert_nil @order.reload.stripe_checkout_session_id
    assert @order.stripe_checkout_creation_pending?
  end

  test "expired but paid session cannot be replaced with another payable session" do
    @order.update!(stripe_checkout_session_id: "cs_existing")
    sessions = Minitest::Mock.new
    2.times { sessions.expect(:retrieve, stripe_session(id: "cs_existing", status: "expired", payment_status: "paid"), [ "cs_existing" ]) }
    with_stripe_sessions(sessions) { assert_raises(CreateStripeCheckoutSession::Unavailable) { service.call } }
    sessions.verify
    assert_equal "cs_existing", @order.reload.stripe_checkout_session_id
  end

  private

  def service
    CreateStripeCheckoutSession.new(order: @order, success_url: "https://example.com/success", cancel_url: "https://example.com/cancel")
  end
end
