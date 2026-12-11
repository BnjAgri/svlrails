require "test_helper"
require "minitest/mock"
require "timeout"
require_relative "../support/sendcloud_orders_helpers"

class AdminShippingHoldsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include SendcloudOrdersHelpers
  self.use_transactional_tests = false

  setup do
    setup_sendcloud_orders
    @admin = users(:admin)
    sign_in @admin
  end

  teardown { cleanup_sendcloud_orders }

  test "blocking and lifting have an administrator and a date while transmission remains a separate action" do
    with_orders_ui do
      no_orders_network do
        original_order = @order.attributes
        hold = record_hold
        assert_equal @admin, hold.blocked_by
        assert_select "#shipping-hold strong", text: "Expédition bloquée"
        assert_select "#shipping-hold time", text: I18n.l(hold.created_at.in_time_zone("Europe/Paris"), format: :long)
        assert_select "#shipping-hold .alert-warning", text: /#{Regexp.escape(@admin.email)}/
        assert_select "button[disabled]", text: "Transmettre à Sendcloud"

        assert_no_difference "OrderShippingHold.count" do
          patch block_shipping_admin_order_path(@order), params: { blocked_by_id: users(:customer).id }
          assert_response :see_other
        end
        post transmit_to_sendcloud_admin_order_path(@order)
        assert_response :unprocessable_entity
        assert_select "#sendcloud-title ~ p.alert-danger", text: /L’expédition est bloquée/
        assert_empty @orders_requests
        assert_equal original_order, @order.reload.attributes

        patch release_shipping_hold_admin_order_path(@order), params: { shipping_hold_id: hold.id, released_by_id: users(:customer).id }
        assert_response :see_other
        follow_redirect!
        assert_select "#shipping-hold", text: /Blocages levés.*Levé le/m
        assert_equal @admin, hold.reload.released_by
        assert_operator hold.released_at, :>=, hold.created_at
        assert_empty @orders_requests
        assert_equal original_order, @order.reload.attributes
        assert Delivery::SendcloudOrders.importable?(@order)

        post transmit_to_sendcloud_admin_order_path(@order)
        assert_response :see_other
        assert_equal 424242, @order.reload.sendcloud_order_id
        assert_equal 1, @orders_requests.count { |request| request.method == "POST" }
      end
    end
  end

  test "a stale release form cannot lift a later hold" do
    first = record_hold
    patch release_shipping_hold_admin_order_path(@order), params: { shipping_hold_id: first.id }
    assert_response :see_other
    released_at = first.reload.released_at

    patch release_shipping_hold_admin_order_path(@order), params: { shipping_hold_id: first.id }
    assert_response :see_other
    assert_equal released_at, first.reload.released_at

    second = record_hold
    patch release_shipping_hold_admin_order_path(@order), params: { shipping_hold_id: first.id }
    assert_response :unprocessable_entity
    assert_select "#shipping-hold .alert-danger", text: /Le blocage a changé/
    assert second.reload.active?
    assert_empty @orders_requests
  end

  test "releasing a hold preserves the trace when the clock has moved backwards" do
    hold = record_hold

    travel_to(hold.created_at - 1.second) do
      patch release_shipping_hold_admin_order_path(@order), params: { shipping_hold_id: hold.id }
      assert_response :see_other
    end

    assert_equal hold.created_at, hold.reload.released_at
    assert_equal @admin, hold.released_by
  end

  test "an imported order shows its Sendcloud ID and manual instructions and rejects a repeat import" do
    with_orders_ui do
      import_sendcloud_order
      @orders_requests.clear
      hold = record_hold
      assert_select "#shipping-hold", text: /déjà importée dans Sendcloud.*vérifiez l’état du colis et de son étiquette/m
      assert_select "#sendcloud-title ~ p", text: /Commande Sendcloud.*424242/
      assert_select "#shipping-hold a[href=?]", Delivery::SendcloudOrders::INCOMING_URL
      post transmit_to_sendcloud_admin_order_path(@order)
      assert_response :unprocessable_entity
      assert_empty @orders_requests
      assert_equal 424242, @order.reload.sendcloud_order_id
      assert @order.paid?
      assert_nil @order.sent_at

      @shipments = [ labeled_shipment ]
      post refresh_sendcloud_status_admin_order_path(@order)
      assert_response :success
      assert_select "#sendcloud-title ~ p[role=status]", "Étiquette créée"
      assert hold.reload.active?
      assert_equal %w[GET GET], @orders_requests.map(&:method)
    end
  end

  test "a timeout leaves an import to verify in Sendcloud before refunding" do
    with_orders_ui do
      @import_error = Net::ReadTimeout.new
      post transmit_to_sendcloud_admin_order_path(@order)
      assert_response :unprocessable_entity
      assert @remote.present?, "The simulated provider accepted the request before the timeout"
      @orders_requests.clear
      record_hold
      assert_select "#shipping-hold", text: /Une transmission a pu atteindre Sendcloud.*Recherchez la commande/m
      assert_select "#sendcloud-title ~ p", text: /Le blocage suspend les relances/
      assert_nil @order.reload.sendcloud_order_id
      post transmit_to_sendcloud_admin_order_path(@order)
      assert_response :unprocessable_entity
      assert_empty @orders_requests
    end
  end

  test "an already running transmission must finish before the hold can be confirmed" do
    entered, finish = Queue.new, Queue.new
    @on_import = -> { entered << true; finish.pop }
    order_id = @order.id
    worker = Thread.new do
      @orders_service.import!(order: Order.find(order_id), administrator: @admin)
    end
    Timeout.timeout(5) { entered.pop }

    assert_no_difference "OrderShippingHold.count" do
      patch block_shipping_admin_order_path(@order)
      assert_response :conflict
      assert_select "#shipping-hold .alert-danger", text: /Une transmission.*avant de rembourser/
    end
    assert_not @order.shipping_blocked?
    finish << true
    assert_equal 424242, Timeout.timeout(5) { worker.value }
    assert_equal 1, @orders_requests.count { |request| request.method == "POST" }

    @orders_requests.clear
    record_hold
    assert_select "#shipping-hold", text: /déjà importée dans Sendcloud/
    with_orders_ui { post transmit_to_sendcloud_admin_order_path(@order) }
    assert_response :unprocessable_entity
    assert_empty @orders_requests
  ensure
    finish << true
    worker&.join(5)
  end

  test "blocking requires a recorded payment" do
    @order.update!(status: :pending, paid_at: nil)
    assert_no_difference "OrderShippingHold.count" do
      patch block_shipping_admin_order_path(@order)
      assert_response :unprocessable_entity
      assert_select "#shipping-hold .alert-danger", text: /Seule une commande payée/
    end
    assert_empty @orders_requests
  end

  test "the two forms require a confirmed administrator and CSRF" do
    endpoints = [ block_shipping_admin_order_path(@order), release_shipping_hold_admin_order_path(@order) ]
    previous_csrf = ActionController::Base.allow_forgery_protection
    confirmed_at = @admin.confirmed_at
    assert_no_difference "OrderShippingHold.count" do
      sign_out @admin
      endpoints.each do |path|
        patch path
        assert_redirected_to new_user_session_path
      end
      sign_in users(:customer)
      endpoints.each do |path|
        patch path
        assert_response :forbidden
      end
      sign_out users(:customer)
      @admin.update!(confirmed_at: nil)
      sign_in @admin
      endpoints.each do |path|
        patch path
        assert_response :forbidden
      end
      @admin.update!(confirmed_at: confirmed_at)
      ActionController::Base.allow_forgery_protection = true
      endpoints.each do |path|
        patch path
        assert_response :unprocessable_entity
      end
    end

    get admin_order_path(@order)
    token = csrf_token(endpoints.first)
    patch endpoints.first, params: { authenticity_token: token }
    assert_response :see_other
    hold = @order.shipping_holds.active.sole
    follow_redirect!
    token = csrf_token(endpoints.last)
    patch endpoints.last, params: { authenticity_token: token, shipping_hold_id: hold.id }
    assert_response :see_other
    assert_not hold.reload.active?
    assert_empty @orders_requests
  ensure
    ActionController::Base.allow_forgery_protection = previous_csrf
    @admin.update!(confirmed_at: confirmed_at)
  end

  private

  def record_hold
    assert_difference "OrderShippingHold.count", 1 do
      patch block_shipping_admin_order_path(@order), params: { blocked_by_id: users(:customer).id }
      assert_response :see_other
      assert_redirected_to admin_order_path(@order, anchor: "shipping-hold")
    end
    follow_redirect!
    @order.shipping_holds.active.sole
  end

  def csrf_token(path)
    css_select("form[action='#{path}'] input[name=authenticity_token]").sole["value"]
  end
end
