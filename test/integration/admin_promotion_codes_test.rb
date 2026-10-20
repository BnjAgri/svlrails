require "test_helper"

class AdminPromotionCodesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @promotion = PromotionCode.create!(code: "FERME10", discount_percent: 10)
  end

  test "admin creates edits and toggles codes with validated commercial parameters" do
    sign_in users(:admin)
    get admin_root_path
    assert_select "a[href=?]", admin_promotion_codes_path, text: "Codes promotionnels"
    get admin_promotion_codes_path
    assert_response :success
    assert_select "h1", "Codes promotionnels"
    get new_admin_promotion_code_path
    assert_select "form.simple_form[action=?]", admin_promotion_codes_path
    assert_select "input[name='promotion_code[active]'][checked]", count: 0
    params = { code: " new_code ", fixed_amount_cents: 500, starts_at: "2026-10-01T10:00", ends_at: "2026-11-01T10:00",
      minimum_subtotal_cents: 3000, max_uses: 25, once_per_customer: true, active: false,
      redemptions_attributes: { customer_email: "private@example.com" }, confirmed_uses: 99, admin: true }
    assert_difference "PromotionCode.count", 1 do
      assert_no_difference "PromotionCodeRedemption.count" do
        post admin_promotion_codes_path, params: { promotion_code: params }
      end
    end
    created = PromotionCode.find_by!(code: "NEW_CODE")
    assert_redirected_to admin_promotion_codes_path
    assert_equal [ 500, 3000, 25, true, false ], created.values_at(:fixed_amount_cents, :minimum_subtotal_cents, :max_uses, :once_per_customer, :active)
    assert_equal Time.zone.parse(params[:starts_at]), created.starts_at
    assert_equal Time.zone.parse(params[:ends_at]), created.ends_at
    get edit_admin_promotion_code_path(created)
    assert_response :success
    patch admin_promotion_code_path(created), params: { promotion_code: { fixed_amount_cents: "", discount_percent: "12.5", active: true } }
    assert_redirected_to admin_promotion_codes_path
    assert_equal BigDecimal("12.5"), created.reload.discount_percent
    assert_nil created.fixed_amount_cents
    assert created.active?
    patch admin_promotion_code_path(created), params: { promotion_code: { active: false } }
    assert_not created.reload.active?
  end

  test "errors render the form without persisting invalid codes or changes" do
    sign_in users(:admin)
    assert_no_difference "PromotionCode.count" do
      post admin_promotion_codes_path, params: { promotion_code: { code: "ferme10", discount_percent: -1 } }
    end
    assert_response :unprocessable_entity
    assert_select ".invalid-feedback"
    original = @promotion.attributes
    patch admin_promotion_code_path(@promotion), params: { promotion_code: { fixed_amount_cents: 500 } }
    assert_response :unprocessable_entity
    assert_select ".alert", text: /un pourcentage OU un montant fixe/
    assert_equal original, @promotion.reload.attributes
  end

  test "admin sees confirmed counts and periods without client emails or deletion controls" do
    sign_in users(:admin)
    @promotion.update!(starts_at: 1.day.ago, ends_at: 1.day.from_now, max_uses: 10)
    @promotion.redemptions.create!(order: orders(:guest), customer_email: "private@example.com", discount_cents: 100,
      promotion_snapshot: @promotion.commercial_snapshot, confirmed_at: Time.current)
    get admin_promotion_codes_path
    assert_response :success
    assert_select "td", text: "1 / 10"
    assert_select "td", text: /fin exclue/
    assert_not_includes response.body, "private@example.com"
    assert_select "input[value=delete]", count: 0
    assert_raises(ActionController::RoutingError) do
      Rails.application.routes.recognize_path(admin_promotion_code_path(@promotion), method: :delete)
    end
  end

  test "customers are denied every administration action" do
    sign_in users(:customer)
    assert_actions_denied(:forbidden)
  end

  test "guests must sign in for every administration action" do
    assert_actions_denied(:redirect)
  end

  test "admin role is rechecked before changes" do
    admin = users(:admin)
    sign_in admin
    get admin_promotion_codes_path
    assert_response :success
    admin.update!(admin: false)
    patch admin_promotion_code_path(@promotion), params: { promotion_code: { active: true } }
    assert_response :forbidden
    assert_not @promotion.reload.active?
  end

  test "editing and validating promotions cannot alter catalogue orders cart or payment behaviour" do
    product = Product.create!(name: "Test", slug: "test-promotion", price_cents: 1750)
    item = orders(:guest).order_items.create!(product: product, quantity: 1, unit_price_cents: 1000)
    original = [ product.attributes, orders(:guest).attributes, item.attributes ]
    sign_in users(:admin)
    patch admin_promotion_code_path(@promotion), params: { promotion_code: { active: true, discount_percent: 100 } }
    ValidatePromotionCode.new(code: "FERME10", items: { product.id => 1 }).call
    assert_equal original, [ product.reload.attributes, orders(:guest).reload.attributes, item.reload.attributes ]
    post cart_items_path, params: { product_id: product.id, quantity: 1, promotion_code: "FERME10", discount_cents: 1750 }
    get cart_path
    assert_select "#cart-subtotal", "17,50 €"
    post checkout_path, params: { checkout: { email: "client@example.com", first_name: "Client", last_name: "Test",
      address: "1 Example Street", postcode: "75001", city: "Paris", promotion_code: "FERME10", discount_cents: 1750 } }
    order = Order.order(:id).last
    assert_equal [ 1750, 0, 0, 1750 ], order.values_at(:subtotal_cents, :discount_cents, :shipping_cents, :total_cents)
    assert_equal 0, PromotionCodeRedemption.count
  end

  private

  def assert_actions_denied(status)
    original = @promotion.attributes
    assert_no_difference [ "PromotionCode.count", "PromotionCodeRedemption.count" ] do
      [ [ :get, admin_promotion_codes_path ], [ :get, new_admin_promotion_code_path ],
        [ :get, edit_admin_promotion_code_path(@promotion) ], [ :post, admin_promotion_codes_path ],
        [ :patch, admin_promotion_code_path(@promotion) ] ].each do |method, path|
        public_send(method, path, params: { promotion_code: { code: "FORBIDDEN", discount_percent: 100, active: true } })
        assert_response status
        assert_redirected_to new_user_session_path if status == :redirect
        assert_not_includes response.body, @promotion.code
        assert_equal original, @promotion.reload.attributes
      end
    end
  end
end
