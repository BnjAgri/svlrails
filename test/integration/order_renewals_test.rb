require "test_helper"

class OrderRenewalsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @customer = users(:customer)
    @order = orders(:guest)
    @order.update!(user: @customer, status: :paid, paid_at: Time.current)
    @product = Product.create!(name: "Sachet de paillettes", slug: "sachet-renouvellement",
      sku: Product::PAILLETTES_LOT_SKU, price_cents: 1750)
    @item = @order.order_items.create!(product: @product, quantity: 4, unit_price_cents: 1500)
  end

  test "the paid order populates an empty cart with current prices and offers" do
    sign_in @customer
    get order_path(@order)
    assert_select "form[action=?][method=post] button", renew_order_path(@order), "Renouveler cette commande"

    assert_no_difference "Order.count" do
      post renew_order_path(@order)
      assert_response :see_other
      assert_redirected_to cart_path
      follow_redirect!
    end
    assert_select "[role=status]", text: /Sachet de paillettes × 4 \(prix actuel 17,50 €\)/
    assert_select "#quantity-#{@product.id}[value='4']"
    assert_select "#cart-subtotal", "66,00 €"
    assert_select "#cart-loyalty-delivery"
    assert_equal 1500, @item.reload.unit_price_cents
  end

  test "renewal adds only the remaining quantity up to the cart limit" do
    sign_in @customer
    post cart_items_path, params: { product_id: @product.id, quantity: SessionCart::MAX_QUANTITY - 1 }
    post renew_order_path(@order)
    follow_redirect!

    assert_select "[role=status]", text: /Sachet de paillettes × 1/
    assert_select "[role=alert]", text: /Sachet de paillettes × 3 \(limite du panier atteinte\)/
    assert_select "#quantity-#{@product.id}[value='#{SessionCart::MAX_QUANTITY}']"
  end

  test "a fully unavailable order leaves the existing cart intact" do
    sign_in @customer
    other = Product.create!(name: "Pot seul", slug: "pot-seul", price_cents: 3200)
    post cart_items_path, params: { product_id: other.id, quantity: 2 }
    @product.update!(active: false)
    post renew_order_path(@order)
    follow_redirect!

    assert_select "[role=alert]", text: /Aucun article ajouté.*Sachet de paillettes × 4 \(indisponible\)/
    assert_select "#quantity-#{other.id}[value='2']"
    assert_select "#cart-product-#{@product.id}", count: 0
  end

  test "renewal requires the verified owner and a confirmed payment" do
    post renew_order_path(@order)
    assert_redirected_to new_user_session_path
    another_customer = User.create!(email: "autre-renouvellement@example.test", password: "password123", confirmed_at: Time.current)
    sign_in another_customer
    post renew_order_path(@order)
    assert_response :not_found

    @order.update!(status: :pending, paid_at: nil)
    sign_in @customer
    get order_path(@order)
    assert_select "button", text: "Renouveler cette commande", count: 0
    post renew_order_path(@order)
    assert_response :not_found
    assert_empty session[:cart].to_h
  end
end
