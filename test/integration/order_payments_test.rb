require "test_helper"
require "minitest/mock"

class OrderPaymentsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @product = Product.create!(name: "Sample", slug: "sample", price_cents: 1200)
    @order = orders(:guest)
    @order.update!(subtotal_cents: 2400, total_cents: 2400, stripe_checkout_session_id: "cs_existing")
    @order.order_items.create!(product: @product, quantity: 2, unit_price_cents: 1200)
  end

  test "guest owner can consult an existing order without confirming payment or clearing a new cart" do
    restore_guest_cookie
    post cart_items_path, params: { product_id: @product.id }
    cart = session[:cart].dup
    Stripe::StripeClient.stub(:new, ->(*) { flunk "Consultation must not call Stripe" }) do
      assert_no_difference [ "Order.count", "StripeCheckoutAttempt.count" ] do
        get order_path(@order), params: { session_id: "cs_forged", payment_status: "paid" }
      end
    end
    assert_response :success
    assert_select "p", text: /Le paiement est en attente de confirmation/
    assert_select "form[action$='/payment']", count: 0
    assert @order.reload.pending?
    assert_nil @order.paid_at
    assert_equal cart, session[:cart]
  end

  test "historical cancel return preserves payment state and only links to consultation" do
    restore_guest_cookie
    post cart_items_path, params: { product_id: @product.id }
    cart = session[:cart].dup
    [ :pending, :paid ].each do |status|
      @order.update!(status: status, paid_at: status == :paid ? Time.current : nil)
      original = @order.attributes
      Stripe::StripeClient.stub(:new, ->(*) { flunk "Browser return must not call Stripe" }) do
        get cancel_payment_order_path(@order)
      end
      assert_redirected_to cart_path
      follow_redirect!
      assert_select "a[href=?]", order_path(@order), text: "Voir ma dernière commande"
      assert_select "a", text: /reprendre son paiement/, count: 0
      assert_equal original, @order.reload.attributes
      assert_equal cart, session[:cart]
    end
  end

  test "other guests cannot consult an order or its historical return by guessing its ID" do
    restore_guest_cookie
    get order_path(@order)
    assert_response :success
    visitor = open_session
    visitor.get order_path(@order)
    visitor.assert_response :not_found
    visitor.get cancel_payment_order_path(@order)
    visitor.assert_response :not_found
  end

  test "signed-in owner can view their order and administrators use their protected back office" do
    @order.update!(user: users(:customer))
    sign_in users(:customer)
    get order_path(@order)
    assert_response :success
    assert_nil session[:checkout_order_id]
    get cancel_payment_order_path(@order)
    assert_redirected_to cart_path
    assert_nil session[:checkout_order_id]
    assert_nil flash[:notice]
    other_customer = open_session
    other_customer.post user_session_path, params: { user: { email: users(:admin).email, password: "password123" } }
    other_customer.assert_response :redirect
    other_customer.get order_path(@order)
    other_customer.assert_response :not_found
    other_customer.get admin_order_path(@order)
    other_customer.assert_response :success
    get admin_order_path(@order)
    assert_response :forbidden
  end

  test "saved order pages retain names and amounts after rename and deactivation" do
    restore_guest_cookie
    original = @order.attributes
    @product.update!(name: "New catalogue name", active: false, price_cents: 9900)
    get order_path(@order)
    assert_response :success
    assert_select "tbody td", text: "Sample"
    assert_select "tbody td", text: "New catalogue name", count: 0
    assert_select "p", text: "Total : 24,00 €"
    assert_equal original, @order.reload.attributes
    assert_equal 1200, @order.order_items.sole.unit_price_cents
    assert_select "form[action$='/payment']", count: 0

    OrderItem.where(order_id: @order.id).update_all(product_name: nil)
    get order_path(@order)
    assert_select "tbody td", text: /New catalogue name.*désignation historique non enregistrée/
    assert_nil @order.order_items.sole.reload.product_name
  end

  test "guest and administrator see the net persisted ten sachet line" do
    @order.order_items.delete_all
    @order.update!(subtotal_cents: 17500, discount_cents: 2500, total_cents: 15000)
    @order.order_items.create!(product: @product, product_sku: "SVL-PAIL-S100", quantity: 10,
      unit_price_cents: 1750, discount_cents: 2500, tax_rate_bps: 550, total_excl_tax_cents: 14218, tax_cents: 782)
    restore_guest_cookie
    get order_path(@order)
    assert_response :success
    assert_select "tbody tr td:last-child", text: "150,00"
    sign_in users(:admin)
    get admin_order_path(@order)
    assert_response :success
    assert_select "tbody tr td:last-child", text: "150,00"
  end

  private

  # Reproduce an encrypted cookie issued before the historical checkout retired.
  # Authentication and ownership still run through the real OrdersController.
  def restore_guest_cookie
    get cart_path
    key = Rails.application.config.session_options.fetch(:key)
    jar = ActionDispatch::Cookies::CookieJar.build(request, {})
    jar.signed_or_encrypted[key] = { value: { "session_id" => SecureRandom.hex(16), "checkout_order_id" => @order.id } }
    cookies[key] = jar[key]
  end
end
