require "test_helper"

class CartTest < ActionDispatch::IntegrationTest
  setup do
    @product = Product.create!(name: "Sample product", slug: "sample", price_cents: 1250)
  end

  test "guest can view the cart and add a product from the homepage" do
    @product.update!(sku: "SVL-COMP-100", net_weight_grams: 100)
    get root_path
    assert_select "#boutique form[action=?] input[name=product_id][value=?]", cart_items_path, @product.id.to_s
    get cart_path
    assert_response :success
    assert_select "#cart-subtotal", "0,00 €"

    add_product
    assert_select "#cart-product-#{@product.id}" do
      assert_select "h2", text: @product.name
      assert_select "input[name=quantity][value='1']"
      assert_select ".unit-price", "12,50 €"
      assert_select ".line-total", "12,50 €"
    end
    assert_select "#cart-subtotal", "12,50 €"
    assert_select "#cart-total-relay", "16,00 €"
    assert_select "#cart-total-home", "18,40 €"
    assert_select ".svl-cart-summary p", text: /Encore 47,50 €.*retrait offert/
  end

  test "adding the same product twice increments a single line" do
    add_product
    add_product
    assert_select ".svl-cart-line", count: 1
    assert_select "input[name=quantity][value='2']"
    assert_select "#cart-subtotal", "25,00 €"
  end

  test "quantity can be updated" do
    add_product
    patch cart_item_path(@product), params: { quantity: 3 }
    assert_redirected_to cart_path
    follow_redirect!
    assert_select "input[name=quantity][value='3']"
    assert_select "#cart-subtotal", "37,50 €"
  end

  test "a product can be removed" do
    add_product
    delete cart_item_path(@product)
    follow_redirect!
    assert_select ".svl-cart-line", count: 0
    assert_select "#cart-subtotal", "0,00 €"
  end

  test "setting quantity to zero removes the line" do
    add_product
    patch cart_item_path(@product), params: { quantity: 0 }
    follow_redirect!
    assert_select ".svl-cart-line", count: 0
  end

  test "cart can be cleared" do
    add_product
    other = Product.create!(name: "Other", slug: "other", price_cents: 100)
    post cart_items_path, params: { product_id: other.id }
    delete cart_path
    follow_redirect!
    assert_select ".svl-cart-line", count: 0
    assert_select "#cart-subtotal", "0,00 €"
  end

  test "inactive and missing products cannot be added" do
    @product.update!(active: false)
    [ @product.id, 0 ].each do |id|
      post cart_items_path, params: { product_id: id }
      assert_redirected_to cart_path
      follow_redirect!
      assert_select ".alert-danger", "Ce produit est indisponible. Vous pouvez le supprimer du panier."
      assert_select ".svl-cart-line", count: 0
    end
  end

  test "subtotal uses current prices across multiple products" do
    add_product(2)
    other = Product.create!(name: "Other", slug: "other", price_cents: 333)
    post cart_items_path, params: { product_id: other.id, quantity: 3 }
    follow_redirect!
    assert_select "#cart-subtotal", "34,99 €"

    @product.update!(price_cents: 1500)
    get cart_path
    assert_select "#cart-subtotal", "39,99 €"
  end

  test "invalid quantities do not change the cart" do
    add_product
    [ -1, "1.5", "invalid", "" ].each do |quantity|
      patch cart_item_path(@product), params: { quantity: quantity }
      follow_redirect!
      assert_select ".alert-danger"
      assert_select "input[name=quantity][value='1']"
    end
    [ 0, -1, "1.5", "invalid" ].each do |quantity|
      post cart_items_path, params: { product_id: @product.id, quantity: quantity }
      follow_redirect!
      assert_select ".alert-danger"
      assert_select "input[name=quantity][value='1']"
    end
  end

  test "inactive and deleted products stay explicit until the customer removes them" do
    add_product
    @product.update!(active: false)
    get cart_path
    assert_select ".svl-cart-line", count: 1
    assert_select "[role=status]", text: /Produit indisponible/
    @product.update!(active: true)
    get cart_path
    assert_select "input[name=quantity][value='1']"
    @product.destroy!
    get cart_path
    assert_select "#cart-subtotal", "À vérifier"
    assert_select ".svl-cart-line", count: 1
    delete cart_item_path(@product.id)
    follow_redirect!
    assert_select ".svl-cart-line", count: 0
  end

  test "different visitors have separate carts" do
    add_product
    other_visitor = open_session
    other_visitor.get cart_path
    other_visitor.assert_select "#cart-subtotal", "0,00 €"
    get cart_path
    assert_select "#cart-subtotal", "12,50 €"
  end

  test "temporarily unavailable products cannot be added or updated but remain removable" do
    add_product
    @product.update!(temporarily_unavailable: true)
    post cart_items_path, params: { product_id: @product.id, quantity: 2 }
    assert_redirected_to cart_path
    follow_redirect!
    assert_select ".alert-danger", "Ce produit est indisponible. Vous pouvez le supprimer du panier."
    assert_select ".svl-cart-line", count: 1
    assert_select "[role=status]", text: /Produit indisponible/
    patch cart_item_path(@product), params: { quantity: 2 }
    follow_redirect!
    assert_select ".alert-danger", "Ce produit est indisponible. Vous pouvez le supprimer du panier."
    assert_select ".svl-cart-line", count: 1
    assert_equal({ @product.id.to_s => 1 }, session[:cart])
    assert @product.reload.active?
  end

  test "oversized individual and combined quantities cannot alter the cart" do
    add_product
    [ :post, :patch ].each do |method|
      path = method == :post ? cart_items_path : cart_item_path(@product)
      public_send(method, path, params: { product_id: @product.id, quantity: 2_147_483_648 })
      follow_redirect!
      assert_select ".alert-danger"
      assert_select "input[name=quantity][value='1']"
    end
    post cart_items_path, params: { product_id: @product.id, quantity: 2_147_483_647 }
    follow_redirect!
    assert_select ".alert-danger"
    assert_select "input[name=quantity][value='1']"
  end

  private

  def add_product(quantity = 1)
    post cart_items_path, params: { product_id: @product.id, quantity: quantity }
    assert_response :see_other
    assert_redirected_to cart_path
    follow_redirect!
    assert_response :success
  end
end
