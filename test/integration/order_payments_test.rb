require "test_helper"
require_relative "../support/stripe_stub"

class OrderPaymentsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include StripeStub

  setup do
    @product = Product.create!(name: "Sample", slug: "sample", price_cents: 1200)
    @old_secret = Rails.application.config.x.stripe.secret_key
    Rails.application.config.x.stripe.secret_key = "sk_test_stub"
  end

  teardown do
    Rails.application.config.x.stripe.secret_key = @old_secret
  end

  test "guest can pay their order and browser prices cannot affect Stripe amounts" do
    order = create_guest_order
    @product.update!(price_cents: 9900)
    sessions = Minitest::Mock.new
    sessions.expect(:create, stripe_session) do |params, _options|
      assert_equal 1200, params[:line_items].sole[:price_data][:unit_amount]
      assert_equal 2, params[:line_items].sole[:quantity]
      assert_equal order_url(order), params[:success_url]
      assert_equal cancel_payment_order_url(order), params[:cancel_url]
      true
    end
    with_stripe_sessions(sessions) do
      post order_payment_path(order), params: { unit_price_cents: 1, quantity: 1, status: "paid" }
    end
    sessions.verify
    assert_response :see_other
    assert_redirected_to "https://checkout.stripe.com/c/pay/cs_test_order"
    assert_equal "cs_test_order", order.reload.stripe_checkout_session_id
    assert order.reload.pending?
    assert_nil order.paid_at
  end

  test "success page cannot confirm payment or clear a new cart" do
    order = create_guest_order
    post cart_items_path, params: { product_id: @product.id }
    cart = request.session[:cart].dup
    get order_path(order), params: { session_id: "cs_forged", payment_status: "paid" }
    assert_response :success
    assert_select "p", text: /Payment confirmation is pending/
    assert order.reload.pending?
    assert_nil order.paid_at
    assert_equal cart, request.session[:cart]
  end

  test "cancel returns to cart with retry link without changing payment state" do
    order = create_guest_order
    post cart_items_path, params: { product_id: @product.id }
    cart = request.session[:cart].dup
    get cancel_payment_order_path(order)
    assert_redirected_to cart_path
    follow_redirect!
    assert_select ".alert-success", text: /Payment was cancelled/
    assert_select "a[href=?]", order_path(order)
    assert order.reload.pending?
    assert_nil order.paid_at
    assert_equal cart, request.session[:cart]
  end

  test "non-pending orders reject payment requests without calling Stripe" do
    order = create_guest_order
    paid_at = Time.current.change(usec: 0)
    order.update!(stripe_checkout_session_id: "cs_existing", paid_at: paid_at)

    %i[paid sent done cancelled].each do |status|
      order.update!(status: status)
      with_stripe_sessions(Minitest::Mock.new) { post order_payment_path(order) }
      assert_response :see_other
      assert_redirected_to order_path(order)
      follow_redirect!
      assert_select ".alert-danger", text: "Only pending orders can be paid."
      assert_select "form[action=?]", order_payment_path(order), count: 0
      assert_equal status.to_s, order.reload.status
      assert_equal paid_at, order.paid_at
      assert_equal "cs_existing", order.stripe_checkout_session_id
    end
  end

  test "other guests cannot view or pay an order by guessing its ID" do
    order = create_guest_order
    visitor = open_session
    visitor.get order_path(order)
    visitor.assert_response :not_found
    visitor.post order_payment_path(order)
    visitor.assert_response :not_found
    visitor.get cancel_payment_order_path(order)
    visitor.assert_response :not_found
  end

  test "signed-in owner can view their order but other users cannot" do
    order = orders(:guest)
    order.update!(user: users(:customer))
    sign_in users(:customer)
    get order_path(order)
    assert_response :success
    other_customer = open_session
    other_customer.post user_session_path, params: { user: { email: users(:admin).email, password: "password123" } }
    other_customer.assert_response :redirect
    other_customer.get order_path(order)
    other_customer.assert_response :not_found
    other_customer.post order_payment_path(order)
    other_customer.assert_response :not_found
  end

  test "Stripe error leaves the saved order available for retry" do
    order = create_guest_order
    sessions = Object.new
    def sessions.create(*)
      raise Stripe::APIConnectionError, "Network error"
    end
    with_stripe_sessions(sessions) { post order_payment_path(order) }
    assert_redirected_to order_path(order)
    follow_redirect!
    assert_select ".alert-danger", text: /please try again/
    assert_select "form[action=?]", order_payment_path(order)
    assert order.reload.pending?
    assert_nil order.stripe_checkout_session_id
  end

  private

  def create_guest_order
    post cart_items_path, params: { product_id: @product.id, quantity: 2 }
    post checkout_path, params: { checkout: { email: "guest@example.com", first_name: "Jane",
      last_name: "Doe", address: "1 Main Street", postcode: "75001", city: "Paris" } }
    Order.order(:id).last
  end
end
