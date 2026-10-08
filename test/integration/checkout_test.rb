require "test_helper"

class CheckoutTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @product = Product.create!(name: "Sample", slug: "sample", price_cents: 1200)
    @details = { email: "guest@example.com", first_name: "Jane", last_name: "Doe",
      address: "1 Main Street", postcode: "75001", city: "Paris" }
  end

  test "guest checkout stores snapshots and current server prices and clears cart after success" do
    add_product
    get cart_path
    assert_select "a[href=?]", new_checkout_path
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
    assert_select ".alert-danger", text: /no longer available/
    assert_equal original_cart, request.session[:cart]
  end
end
