require "test_helper"

class AdminProductsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @product = Product.create!(name: "Pot", slug: "pot", sku: "POT", price_cents: 3950)
  end

  test "admin lists creates and edits all commercial fields" do
    sign_in users(:admin)
    get admin_products_path
    assert_response :success
    assert_select "a[href=?]", edit_admin_product_path(@product)
    get new_admin_product_path
    assert_response :success
    assert_select "form.simple_form[action=?]", admin_products_path
    attributes = { name: "Sachet", slug: "sachet", sku: "S100", price_cents: 1750,
      short_description: "Court", description: "Complet", net_weight_grams: 100,
      shipping_weight_grams: 120, packaging_type: "Sachet souple", ingredients: "Spiruline",
      storage_instructions: "Au sec", image_url: "https://res.cloudinary.com/example/image/upload/test.jpg",
      image_alt: "Un sachet", active: false }
    assert_difference "Product.count" do
      post admin_products_path, params: { product: attributes.merge(admin: true, user_id: users(:customer).id) }
    end
    assert_redirected_to admin_products_path
    created = Product.find_by!(slug: "sachet")
    attributes.each { |key, value| assert_equal value, created.public_send(key) }
    get edit_admin_product_path(created)
    assert_response :success
    patch admin_product_path(created), params: { product: { name: "Sachet modifié", price_cents: 1800, active: true } }
    assert_redirected_to admin_products_path
    assert_equal [ "Sachet modifié", 1800, true ], created.reload.values_at(:name, :price_cents, :active)
  end

  test "invalid inputs render errors and preserve stored values" do
    sign_in users(:admin)
    assert_no_difference "Product.count" do
      post admin_products_path, params: { product: { name: "", slug: "pot", sku: "POT", price_cents: -1 } }
    end
    assert_response :unprocessable_entity
    assert_select ".invalid-feedback"
    original = @product.attributes
    patch admin_product_path(@product), params: { product: { price_cents: "1.5", net_weight_grams: -1 } }
    assert_response :unprocessable_entity
    assert_equal original, @product.reload.attributes
  end

  test "deactivation and price changes preserve orders and pricing rules" do
    sign_in users(:admin)
    order = orders(:guest)
    item = order.order_items.create!(product: @product, quantity: 2, unit_price_cents: 3950)
    rule = @product.pricing_rules.create!(discount_percent: 10)
    originals = [ order.attributes, item.attributes, rule.attributes ]
    patch admin_product_path(@product), params: { product: { active: false, price_cents: 4000, name: "Pot renommé" } }
    assert_redirected_to admin_products_path
    assert_not @product.reload.active?
    assert_equal originals, [ order.reload.attributes, item.reload.attributes, rule.reload.attributes ]
    assert_not @product.destroy
    assert Product.exists?(@product.id)
    assert PricingRule.exists?(rule.id)
  end

  test "customers cannot access any product administration action" do
    sign_in users(:customer)
    assert_access_denied(:forbidden)
  end

  test "guests must authenticate for every action" do
    assert_access_denied(:redirect)
  end

  test "admin role is checked again on mutations" do
    admin = users(:admin)
    sign_in admin
    get admin_products_path
    assert_response :success
    admin.update!(admin: false)
    patch admin_product_path(@product), params: { product: { active: false } }
    assert_response :forbidden
    assert @product.reload.active?
  end

  test "only admins preview inactive products without public access or purchase controls" do
    @product.update!(active: false)
    original = @product.attributes
    get preview_admin_product_path(@product)
    assert_redirected_to new_user_session_path
    sign_in users(:customer)
    get preview_admin_product_path(@product)
    assert_response :forbidden
    sign_in users(:admin)
    get preview_admin_product_path(@product)
    assert_response :success
    assert_select "body.svl-public"
    assert_select "h1", @product.name
    assert_select "meta[name=robots][content='noindex, nofollow']"
    assert_select "script[type='application/ld+json']", count: 0
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_equal "noindex, nofollow", response.headers["X-Robots-Tag"]
    assert_select "form[action=?]", cart_items_path, count: 0
    assert_select "button[disabled]", text: "Achat désactivé en prévisualisation"
    assert_equal original, @product.reload.attributes
    admin = users(:admin)
    admin.update!(admin: false)
    get preview_admin_product_path(@product)
    assert_response :forbidden
  end

  test "admin manages temporary unavailability independently of publication" do
    sign_in users(:admin)
    patch admin_product_path(@product), params: { product: { active: false, temporarily_unavailable: true } }
    assert_redirected_to admin_products_path
    assert @product.reload.temporarily_unavailable?
    assert_not @product.active?
    get edit_admin_product_path(@product)
    assert_select "input[name='product[temporarily_unavailable]'][type=checkbox][checked]"
  end

  private

  def assert_access_denied(status)
    original = @product.attributes
    assert_no_difference "Product.count" do
      [ [ :get, admin_products_path ], [ :get, new_admin_product_path ],
        [ :get, edit_admin_product_path(@product) ], [ :post, admin_products_path ],
        [ :patch, admin_product_path(@product) ] ].each do |method, path|
        public_send(method, path, params: { product: { name: "Forbidden", active: false, admin: true } })
        assert_response status
        assert_redirected_to new_user_session_path if status == :redirect
        assert_equal original, @product.reload.attributes
      end
    end
  end
end
