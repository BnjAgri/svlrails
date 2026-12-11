require "test_helper"

class AdminOrdersTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @order = orders(:guest)
    @order.update!(status: :done, subtotal_cents: 2468, discount_cents: 345,
      shipping_cents: 567, total_cents: 2690,
      created_at: Time.zone.parse("2026-10-01 09:00:00"),
      paid_at: Time.zone.parse("2026-10-02 10:00:00"),
      sent_at: Time.zone.parse("2026-10-03 11:00:00"),
      completed_at: Time.zone.parse("2026-10-04 12:00:00"),
      stripe_checkout_session_id: "cs_admin_order", stripe_payment_intent_id: "pi_admin_order")
    product = Product.create!(name: "Admin sample", slug: "admin-sample", price_cents: 9900)
    @order.order_items.create!(product: product, quantity: 2, unit_price_cents: 1234)
  end

  test "admin can access index with order details and link" do
    sign_in users(:admin)
    get admin_orders_path, headers: { "Accept-Language" => "en-US,en;q=0.9" }
    assert_response :success
    assert_select "html[lang=fr]"
    assert_select "h1", "Commandes"
    assert_select "tbody tr", count: 1 do
      assert_select "a[href=?]", admin_order_path(@order), text: @order.id.to_s
      assert_select "td", text: /Guest Customer\s+#{Regexp.escape(@order.customer_email)}/
      [ "26,90", "Terminée",
        I18n.l(@order.created_at, format: :long), I18n.l(@order.paid_at, format: :long) ].each do |value|
        assert_select "td", text: value
      end
    end
  end

  test "admin can view order financial values and historical item prices" do
    sign_in users(:admin)
    get admin_order_path(@order)
    assert_response :success
    assert_select "h1", "Commande n°#{@order.id}"
    assert_select "p", "Statut actuel : Terminée"
    assert_select "p", @order.customer_email
    assert_select "address", text: /Guest Customer\s+1 Example Street\s+75001 Paris/
    assert_select "tbody tr", count: 1 do
      [ "Admin sample", "2", "12,34", "24,68" ].each { |value| assert_select "td", text: value }
    end
    { "Sous-total" => "24,68 EUR", "Remise" => "3,45 EUR", "Livraison" => "5,67 EUR",
      "Total" => "26,90 EUR", "Identifiant de la session Stripe" => "cs_admin_order",
      "Identifiant de l’intention de paiement Stripe" => "pi_admin_order", "Créée le" => I18n.l(@order.created_at, format: :long),
      "Payée le" => I18n.l(@order.paid_at, format: :long), "Expédiée le" => I18n.l(@order.sent_at, format: :long),
      "Terminée le" => I18n.l(@order.completed_at, format: :long) }.each do |label, value|
      assert_select "dt", text: label do |elements|
        assert_equal value, elements.first.next_element.text.strip
      end
    end
    assert_select "form[action=?]", transmit_to_sendcloud_admin_order_path(@order), count: 1
    assert_select "form[action=?]", block_shipping_admin_order_path(@order), count: 1
    assert_select "form", count: 2
    assert_select "input:not([type=hidden]), textarea, select", count: 0
  end

  test "non-admin cannot access either order page" do
    sign_in users(:customer)
    [ admin_orders_path, admin_order_path(@order) ].each do |path|
      get path
      assert_response :forbidden
      assert_no_match @order.customer_email, response.body
    end
  end

  test "pickup details show historically recorded search and pickup addresses in separate sections" do
    sign_in users(:admin)
    selection = { "mode" => "relay", "recipient" => { "phone" => "0600000000" },
      "search_address" => { "street" => "8 rue de Recherche", "postcode" => "84000", "city" => "Ville fictive" },
      "service" => { "kind" => "locker", "name" => "Consigne de test", "street" => "4 place du Retrait",
        "postcode" => "84200", "city" => "Ville du point", "reference" => "000042" } }
    Order.where(id: @order.id).update_all(delivery_snapshot: { "selection" => selection })

    get admin_order_path(@order)
    assert_response :success
    assert_select "section[aria-labelledby=order-customer-heading]" do
      assert_select "h2", "Coordonnées du client"
      assert_select "p", "Téléphone : 0600000000"
      assert_select "h3", "Adresse saisie pour la recherche"
      assert_select "p", "8 rue de Recherche, 84000 Ville fictive"
    end
    assert_select "section[aria-labelledby=order-destination-heading]" do
      assert_select "h2", "Locker choisi"
      assert_select "p", "Consigne de test"
      assert_select "address", "4 place du Retrait, 84200 Ville du point"
      assert_select "p", "Identifiant : 000042"
    end

    selection["service"]["kind"] = "relay"
    Order.where(id: @order.id).update_all(delivery_snapshot: { "selection" => selection })
    get admin_order_path(@order)
    assert_response :success
    assert_select "#order-destination-heading", "Point Relais choisi"
    assert_select "h3", "Adresse saisie pour la recherche"

    selection.delete("search_address")
    selection["service"].delete("reference")
    Order.where(id: @order.id).update_all(delivery_snapshot: { "selection" => selection })
    get admin_order_path(@order)
    assert_response :success
    assert_select "#order-customer-heading + p", "Guest Customer"
    assert_select "h3", text: "Adresse saisie pour la recherche", count: 0
    assert_select "#order-destination-heading", "Point Relais choisi"
    assert_select "section[aria-labelledby=order-destination-heading] p", text: /Identifiant/, count: 0
  end

  test "home order retains the delivery heading and stored shipping address" do
    sign_in users(:admin)
    selection = { "mode" => "home", "recipient" => { "phone" => "0600000000" },
      "search_address" => { "street" => "Autre adresse fictive" } }
    Order.where(id: @order.id).update_all(delivery_snapshot: { "selection" => selection })

    get admin_order_path(@order)
    assert_response :success
    assert_select "#order-destination-heading", "Adresse de livraison"
    assert_select "section[aria-labelledby=order-destination-heading] address", text: /1 Example Street\s+75001 Paris/
    assert_select "h3", text: "Adresse saisie pour la recherche", count: 0
  end

  test "unauthenticated visitor must sign in for either order page" do
    [ admin_orders_path, admin_order_path(@order) ].each do |path|
      get path
      assert_redirected_to new_user_session_path
      assert_no_match @order.customer_email, response.body
    end
  end

  test "admin permission is rechecked for order pages" do
    admin = users(:admin)
    sign_in admin
    get admin_orders_path
    assert_response :success
    admin.update!(admin: false)
    get admin_order_path(@order)
    assert_response :forbidden
    get admin_orders_path
    assert_response :forbidden
  end

  test "status filter only displays matching orders" do
    pending_order = Order.create!(customer_email: "pending@example.com", shipping_first_name: "Pending",
      shipping_last_name: "Customer", shipping_address: "2 Example Street",
      shipping_postcode: "75001", shipping_city: "Paris")
    sign_in users(:admin)
    get admin_orders_path, params: { status: "pending" }
    assert_response :success
    assert_select "tbody tr", count: 1
    assert_select "a[href=?]", admin_order_path(pending_order)
    assert_select "a[href=?]", admin_order_path(@order), count: 0
    assert_select "option[selected]", text: "En attente de paiement"

    get admin_orders_path, params: { status: "paid" }
    assert_response :success
    assert_select "tbody tr", count: 0
    assert_select "p", "Aucune commande trouvée."
  end

  test "unknown status filter safely shows all orders" do
    sign_in users(:admin)
    get admin_orders_path, params: { status: "invalid" }
    assert_response :success
    assert_select "a[href=?]", admin_order_path(@order)
  end

  test "orders without optional payment details render successfully" do
    @order.update!(status: :pending, paid_at: nil, sent_at: nil, completed_at: nil,
      stripe_checkout_session_id: nil, stripe_payment_intent_id: nil)
    sign_in users(:admin)
    get admin_orders_path
    assert_response :success
    assert_select "tbody tr td:last-child", text: ""
    get admin_order_path(@order)
    assert_response :success
    assert_select "dd", text: "—", count: 5
  end

  test "missing order returns not found for admin" do
    sign_in users(:admin)
    get admin_order_path(id: "missing")
    assert_response :not_found
  end

  test "admin order routes allow only reads and explicit transitions" do
    routes = Rails.application.routes.routes.select { |route| route.defaults[:controller] == "admin/orders" }
    assert_equal %w[block_shipping cancel index mark_done mark_sent prepare_parcel refresh_sendcloud_status release_shipping_hold show transmit_to_sendcloud],
      routes.map { |route| route.defaults[:action] }.sort
    routes.each do |route|
      expected_verb = if %w[prepare_parcel transmit_to_sendcloud refresh_sendcloud_status].include?(route.defaults[:action])
        "POST"
      else
        %w[index show].include?(route.defaults[:action]) ? "GET" : "PATCH"
      end
      assert_equal expected_verb, route.verb
    end
    [ :post, :patch, :put, :delete ].each do |method|
      [ admin_orders_path, admin_order_path(@order) ].each do |path|
        assert_raises(ActionController::RoutingError) do
          Rails.application.routes.recognize_path(path, method: method)
        end
      end
    end
    assert_raises(ActionController::RoutingError) do
      Rails.application.routes.recognize_path("#{admin_order_path(@order)}/edit", method: :get)
    end
    { create_label: :post, label: :get }.each do |action, method|
      assert_raises(ActionController::RoutingError) do
        Rails.application.routes.recognize_path("#{admin_order_path(@order)}/#{action}", method: method)
      end
    end
  end

  test "admin displays stored designations and labels legacy fallback names" do
    item = @order.order_items.sole
    item.product.update!(name: "Current catalogue name", active: false, price_cents: 100)
    sign_in users(:admin)
    get admin_order_path(@order)
    assert_select "tbody td", text: "Admin sample"
    assert_select "tbody td", text: "12,34"
    OrderItem.where(id: item.id).update_all(product_name: nil)
    get admin_order_path(@order)
    assert_select "tbody td", text: /Current catalogue name.*désignation historique non enregistrée/
    assert_nil item.reload.product_name
  end
end
