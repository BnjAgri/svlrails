require "test_helper"

class CheckoutTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActionMailer::TestHelper

  setup do
    @product = Product.create!(name: "Sample", slug: "sample", price_cents: 1200)
    @details = { email: "guest@example.com", first_name: "Jane", last_name: "Doe",
      address: "1 Main Street", postcode: "75001", city: "Paris" }
  end

  test "guest checkout stores snapshots and current server prices and clears cart after success" do
    add_product
    get cart_path
    assert_select "button[disabled]", "Commander"
    get new_checkout_path
    assert_response :success
    @product.update!(price_cents: 1500)

    assert_difference [ "Order.count", "OrderItem.count" ], 1 do
      post checkout_path, params: { checkout: @details.merge(user_id: users(:admin).id,
        status: "paid", subtotal_cents: 1, total_cents: 1, shipping_cents: 999,
        discount_cents: 999, unit_price_cents: 1, paid_at: Time.current) }
    end
    assert_response :see_other
    order = Order.order(:id).last
    assert_nil order.user_id
    assert order.pending?
    assert_nil order.paid_at
    assert_equal @details.values, order.values_at(:customer_email, :shipping_first_name,
      :shipping_last_name, :shipping_address, :shipping_postcode, :shipping_city)
    assert_equal [ 3000, 0, 0, 3000 ], order.values_at(:subtotal_cents, :discount_cents, :shipping_cents, :total_cents)
    assert_equal [ @product.id, 2, 1500 ], order.order_items.sole.values_at(:product_id, :quantity, :unit_price_cents)
    assert_equal "Sample", order.order_items.sole.product_name
    assert_nil request.session[:cart]
    follow_redirect!
    assert_select ".alert-success", text: /pending/
    assert_select "h1", "Order ##{order.id}"
  end

  test "signed in checkout prefills details and allows a different shipping snapshot" do
    user = users(:customer)
    user.update!(last_name: "Customer", address: "Old address", postcode: "69001", city: "Lyon")
    sign_in user
    add_product
    get new_checkout_path
    { email: user.email, first_name: user.first_name, last_name: user.last_name,
      address: user.address, postcode: user.postcode, city: user.city }.each do |field, value|
      assert_select "input[name='checkout[#{field}]'][value=?]", value
    end
    assert_difference "Order.count", 1 do
      post checkout_path, params: { checkout: @details }
    end
    order = Order.order(:id).last
    assert_equal user, order.user
    assert_equal "1 Main Street", order.shipping_address
    assert_equal "guest@example.com", order.customer_email
    assert_equal "Old address", user.reload.address
    assert order.pending?
  end

  test "empty cart cannot checkout" do
    get new_checkout_path
    assert_redirected_to cart_path
    assert_no_difference [ "Order.count", "OrderItem.count" ] do
      post checkout_path, params: { checkout: @details }
    end
    assert_response :unprocessable_content
    assert_select ".alert-danger", text: /cart is empty/
  end

  test "invalid order preserves the cart and entered fields for retry" do
    add_product
    original_cart = request.session[:cart].dup
    assert_no_difference [ "Order.count", "OrderItem.count" ] do
      post checkout_path, params: { checkout: @details.merge(email: "") }
    end
    assert_response :unprocessable_content
    assert_select ".alert-danger", text: /email can't be blank/
    assert_select "input[name='checkout[address]'][value=?]", "1 Main Street"
    assert_equal original_cart, request.session[:cart]
    assert_difference "Order.count", 1 do
      post checkout_path, params: { checkout: @details }
    end
    assert_response :see_other
  end

  test "an oversized cart total returns a validation error and preserves the cart" do
    post cart_items_path, params: { product_id: @product.id, quantity: 2_000_000 }
    original_cart = request.session[:cart].dup
    assert_no_difference [ "Order.count", "OrderItem.count" ] do
      post checkout_path, params: { checkout: @details }
    end
    assert_response :unprocessable_content
    assert_select ".alert-danger", text: /cart total is too large/
    assert_equal original_cart, request.session[:cart]
  end

  test "inactive product blocks the entire checkout and preserves cart" do
    assert_unavailable_cart { @product.update!(active: false) }
  end

  test "deleted product blocks the entire checkout and preserves cart" do
    assert_unavailable_cart { @product.destroy! }
  end

  test "HTTP retries return the saved order without modifying snapshots or notifying again" do
    add_product
    get new_checkout_path
    token = css_select("input[name='checkout[attempt_token]']").sole["value"]
    assert_enqueued_emails(2) { post checkout_path, params: { checkout: @details.merge(attempt_token: token) } }
    order = Order.order(:id).last
    original = order.attributes
    @product.update!(price_cents: 9900)
    assert_no_difference [ "Order.count", "OrderItem.count" ] do
      assert_no_enqueued_emails do
        post checkout_path, params: { checkout: @details.merge(email: "different@example.test", attempt_token: token) }
        assert_redirected_to order_path(order)
        post checkout_path, params: { checkout: @details.merge(attempt_token: SecureRandom.hex(32)) }
        assert_redirected_to order_path(order)
      end
    end
    assert_equal original, order.reload.attributes
    assert_equal 2400, order.total_cents
  end

  test "replay of the pre-success cookie recovers a lost response and guest access" do
    add_product
    key = Rails.application.config.session_options.fetch(:key)
    original_cookie = cookies[key]
    post checkout_path, params: { checkout: @details }
    order = Order.order(:id).last
    cookies[key] = original_cookie
    assert_no_difference [ "Order.count", "OrderItem.count" ] do
      assert_no_enqueued_emails { post checkout_path, params: { checkout: @details } }
    end
    assert_redirected_to order_path(order)
    assert_nil request.session[:cart]
    follow_redirect!
    assert_response :success
    assert_select "h1", text: "Order ##{order.id}"
  end

  test "a subsequent voluntary purchase gets a new attempt even with identical products" do
    add_product
    post checkout_path, params: { checkout: @details }
    first_order = Order.order(:id).last
    first_token = request.session[:checkout_cart_token]
    add_product
    assert_not_equal first_token, request.session[:checkout_cart_token]
    assert_difference [ "Order.count", "OrderItem.count" ], 1 do
      assert_enqueued_emails(2) { post checkout_path, params: { checkout: @details } }
    end
    assert_not_equal first_order.id, Order.order(:id).last.id
  end

  test "replaying an old form does not erase a new shopping cart" do
    add_product
    post checkout_path, params: { checkout: @details }
    first_order = Order.order(:id).last
    old_token = first_order.checkout_attempt.token
    add_product
    new_token = request.session[:checkout_cart_token]
    new_cart = request.session[:cart].dup
    assert_no_difference "Order.count" do
      post checkout_path, params: { checkout: @details.merge(attempt_token: old_token) }
    end
    assert_redirected_to order_path(first_order)
    assert_equal new_token, request.session[:checkout_cart_token]
    assert_equal new_cart, request.session[:cart]
    post checkout_path, params: { checkout: @details.merge(attempt_token: new_token) }
    assert_not_equal first_order.id, Order.order(:id).last.id
  end

  test "another guest cannot redeem a checkout token even with their own cart" do
    add_product
    post checkout_path, params: { checkout: @details }
    order = Order.order(:id).last
    visitor = open_session
    visitor.post cart_items_path, params: { product_id: @product.id }
    assert_no_difference "Order.count" do
      visitor.post checkout_path, params: { checkout: @details.merge(attempt_token: order.checkout_attempt.token) }
    end
    visitor.assert_response :not_found
    visitor.get order_path(order)
    visitor.assert_response :not_found
  end

  test "completed checkout cannot be claimed by another signed in account" do
    sign_in users(:customer)
    add_product
    post checkout_path, params: { checkout: @details }
    order = Order.order(:id).last
    token = order.checkout_attempt.token
    sign_in users(:admin)
    assert_no_difference "Order.count" do
      assert_no_enqueued_emails { post checkout_path, params: { checkout: @details.merge(attempt_token: token) } }
    end
    assert_response :not_found
    assert_equal users(:customer).id, order.reload.user_id
  end

  test "business validation failure keeps the attempt available for a genuine retry" do
    add_product
    get new_checkout_path
    token = css_select("input[name='checkout[attempt_token]']").sole["value"]
    assert_no_enqueued_emails do
      post checkout_path, params: { checkout: @details.merge(email: "", attempt_token: token) }
    end
    assert_response :unprocessable_content
    assert_nil CheckoutAttempt.find_by!(token: token).order_id
    assert_select "input[name='checkout[attempt_token]'][value=?]", token
    assert_difference "Order.count", 1 do
      assert_enqueued_emails(2) { post checkout_path, params: { checkout: @details.merge(attempt_token: token) } }
    end
    assert_response :see_other
  end

  test "replaying a paid order does not falsely announce a new pending order" do
    add_product
    post checkout_path, params: { checkout: @details }
    order = Order.order(:id).last
    order.update!(status: :paid)
    assert_no_enqueued_emails { post checkout_path, params: { checkout: @details } }
    follow_redirect!
    assert_select ".alert-success", text: /already exists/
    assert_select ".alert-success", text: /no payment has been taken/, count: 0
    assert order.reload.paid?
  end

  test "a guest can sign in after opening checkout and complete the same cart attempt" do
    add_product
    get new_checkout_path
    token = css_select("input[name='checkout[attempt_token]']").sole["value"]
    sign_in users(:customer)
    post checkout_path, params: { checkout: @details.merge(attempt_token: token) }
    assert_response :see_other
    order = CheckoutAttempt.find_by!(token: token).order
    assert_equal users(:customer).id, order.user_id
  end

  test "an identical arbitrary request key is not shared globally between two clients" do
    key = SecureRandom.hex(32)
    add_product
    visitor = open_session
    visitor.post cart_items_path, params: { product_id: @product.id, quantity: 2 }
    assert_difference "Order.count", 2 do
      post checkout_path, params: { checkout: @details.merge(attempt_token: key) }
      visitor.post checkout_path, params: { checkout: @details.merge(attempt_token: key) }
    end
    assert_response :see_other
    visitor.assert_response :see_other
    assert_not_equal response.location, visitor.response.location
  end

  test "an explicit new add after a lost response starts a fresh purchase without old quantities" do
    add_product
    key = Rails.application.config.session_options.fetch(:key)
    old_cookie = cookies[key]
    post checkout_path, params: { checkout: @details }
    first_order = Order.order(:id).last
    cookies[key] = old_cookie
    add_product
    assert_equal({ @product.id.to_s => 2 }, request.session[:cart])
    assert_difference "Order.count", 1 do
      post checkout_path, params: { checkout: @details }
    end
    order = Order.order(:id).last
    assert_not_equal first_order.id, order.id
    assert_equal 2400, order.total_cents
  end

  test "saved order pages retain names and amounts after rename and deactivation" do
    add_product
    post checkout_path, params: { checkout: @details }
    order = Order.order(:id).last
    original = order.attributes
    @product.update!(name: "New catalogue name", active: false, price_cents: 9900)
    get order_path(order)
    assert_response :success
    assert_select "tbody td", text: "Sample"
    assert_select "tbody td", text: "New catalogue name", count: 0
    assert_select "p", text: "Total: 24.00 EUR"
    assert_equal original, order.reload.attributes
    assert_equal 1200, order.order_items.sole.unit_price_cents

    OrderItem.where(order_id: order.id).update_all(product_name: nil)
    get order_path(order)
    assert_select "tbody td", text: /New catalogue name.*désignation historique non enregistrée/
    assert_nil order.order_items.sole.reload.product_name
  end

  test "a product becoming temporarily unavailable after adding blocks a new order and preserves the retry" do
    add_product
    get new_checkout_path
    token = css_select("input[name='checkout[attempt_token]']").sole["value"]
    original_cart = request.session[:cart].dup
    @product.update!(temporarily_unavailable: true)
    assert_no_difference [ "Order.count", "OrderItem.count" ] do
      assert_no_enqueued_emails { post checkout_path, params: { checkout: @details.merge(attempt_token: token) } }
    end
    assert_response :unprocessable_content
    assert_select ".alert-danger", text: /Un produit est indisponible.*modifier votre panier/
    assert_select "a[href=?]", cart_path, text: "Review cart"
    assert_equal original_cart, request.session[:cart]
    assert_nil CheckoutAttempt.find_by!(token: token).order_id
    @product.update!(temporarily_unavailable: false)
    assert_difference "Order.count", 1 do
      post checkout_path, params: { checkout: @details.merge(attempt_token: token) }
    end
    assert_redirected_to order_path(Order.order(:id).last)
  end

  test "unavailable catalogue products do not change existing or paid orders on replay" do
    add_product
    post checkout_path, params: { checkout: @details }
    order = Order.order(:id).last
    token = order.checkout_attempt.token
    @product.update!(temporarily_unavailable: true, active: false, price_cents: 9999)
    [ :pending, :paid ].each do |status|
      order.update!(status: status)
      original, items = order.attributes, order.order_items.map(&:attributes)
      assert_no_difference [ "Order.count", "OrderItem.count" ] do
        assert_no_enqueued_emails { post checkout_path, params: { checkout: @details.merge(attempt_token: token) } }
      end
      assert_redirected_to order_path(order)
      assert_equal original, order.reload.attributes
      assert_equal items, order.order_items.reload.map(&:attributes)
    end
  end

  private

  def add_product
    post cart_items_path, params: { product_id: @product.id, quantity: 2 }
    assert_redirected_to cart_path
  end

  def assert_unavailable_cart
    add_product
    other = Product.create!(name: "Other", slug: "other", price_cents: 500)
    post cart_items_path, params: { product_id: other.id }
    original_cart = request.session[:cart].dup
    yield
    assert_no_difference [ "Order.count", "OrderItem.count" ] do
      post checkout_path, params: { checkout: @details }
    end
    assert_response :unprocessable_content
    assert_select ".alert-danger", text: /Un produit est indisponible.*modifier votre panier/
    assert_equal original_cart, request.session[:cart]
  end
end
