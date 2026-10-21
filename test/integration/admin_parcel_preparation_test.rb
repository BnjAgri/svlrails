require "test_helper"
require "minitest/mock"

class AdminParcelPreparationTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @order = orders(:guest)
    @product = Product.create!(name: "Pot préparation", slug: "parcel-pot", sku: "SVL-PAIL-P250",
      net_weight_grams: 250, shipping_weight_grams: 300, price_cents: 3950)
    @order.order_items.create!(product: @product, quantity: 2, unit_price_cents: 3950)
    sign_in users(:admin)
  end

  test "form defaults to proposed weight and displays recorded Locker without confusing recipient and relay" do
    record_delivery(kind: "locker")
    no_network { get admin_order_path(@order) }
    assert_response :success
    assert_select "form[action=?][method=post]", prepare_parcel_admin_order_path(@order) do
      assert_select "input[name=weight_grams][type=number][value='620'][step='1']"
      assert_select "input[type=submit][value=?]", "Actualiser la préparation"
    end
    assert_select "dd", text: "Locker"
    assert_select "dd", text: "000042"
    assert_select "dd", text: "Point fictif — 2 rue du Relais, 84000 Ville fictive, FR"
    assert_select "dd", text: "Guest Customer"
    assert_select "dd", text: "0612345678"
    assert_select "dd", text: "mondial_relay:synthetic"
    assert_select "p", text: /Création d’étiquette non activée/
    assert_select "p", text: /Aucune pesée obligatoire/
    assert_select "p", text: /proviennent d’une simulation/
  end

  test "Point Relais and Home modes use their recorded destination without inventing operational availability" do
    { "relay" => [ "relay", "Point Relais" ], "home" => [ "home", "Domicile" ] }.each do |mode, (kind, label)|
      record_delivery(mode: mode, kind: kind)
      no_network { get admin_order_path(@order) }
      assert_response :success
      assert_select "dd", text: label
      assert_select "p", text: /ne garantit pas sa disponibilité actuelle/
      assert_select "dt", text: "Référence Point Relais / Locker", count: mode == "relay" ? 1 : 0
    end
  end

  test "historical orders disclose missing mode sender and phone without deriving mode from fees" do
    @order.update!(shipping_cents: 890, total_cents: 890)
    no_network { get admin_order_path(@order) }
    assert_select "dd", text: "Non enregistré"
    assert_select "p", text: /mode de livraison n’a pas été enregistré/
    assert_select "dd", text: "Non configurée", count: 2
    assert_select "dd", text: "Non renseigné"
  end

  test "sender and option configuration display no credentials" do
    config = Delivery::SendcloudConfiguration.new(public_key: "synthetic-public", secret_key: "synthetic-secret",
      sender_street: "1 rue Expéditeur", sender_postcode: "84000", sender_city: "Ville source",
      shipping_option_code: "mondial_relay:configured-synthetic")
    Delivery::SendcloudConfiguration.stub(:new, config) do
      no_network { get admin_order_path(@order) }
    end
    assert_select "dd", text: "1 rue Expéditeur, 84000 Ville source, FR"
    assert_select "dd", text: "mondial_relay:configured-synthetic"
    assert_no_match "synthetic-public", response.body
    assert_no_match "synthetic-secret", response.body
  end

  test "admin can correct the weight without persisting shipping financial or product data" do
    record_delivery
    original = [ @order.reload.attributes, @order.order_items.map(&:attributes), @product.reload.attributes ]
    assert_no_difference [ "Order.count", "OrderItem.count", "SolidQueue::Job.count", "StripeCheckoutAttempt.count", "PromotionReservation.count" ] do
      no_network do
        post prepare_parcel_admin_order_path(@order), params: { weight_grams: "615", status: "sent", price_cents: 1,
          shipping_cents: 0, sku: "FORGED", quantity: 1000, packaging_id: "G/7", shipping_address: "FORGED" }
      end
    end
    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_select "input[name=weight_grams][value='615']"
    assert_select "dd", text: "615 g"
    assert_select "dd", text: "620 g (référence constatée ou estimation supérieure)"
    assert_select ".alert-success", text: /Aucune étiquette créée/
    assert_equal original, [ @order.reload.attributes, @order.order_items.reload.map(&:attributes), @product.reload.attributes ]
    no_network { get admin_order_path(@order) }
    assert_select "input[name=weight_grams][value='620']"
    assert_select "dt", text: "Poids retenu pour la préparation", count: 0
    assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckoutAccess.public! }
  end

  test "omitted weight uses default and invalid weights fail with a useful response" do
    no_network { post prepare_parcel_admin_order_path(@order) }
    assert_response :success
    assert_select "dd", text: "620 g"
    [ "", "0", "-1", "609", "abc", "620.5", "10000000", [ "620" ], { value: "620" } ].each do |invalid|
      no_network { post prepare_parcel_admin_order_path(@order), params: { weight_grams: invalid } }
      assert_response :unprocessable_entity
      assert_select "#parcel-preparation-title"
      assert_select ".alert-danger", text: /poids doit être un entier positif/
      assert_select ".alert-success", count: 0
      assert_select "dt", text: "Poids retenu pour la préparation", count: 0
    end
  end

  test "mixed composition allows local correction without individual basket approval" do
    soft = Product.create!(name: "Sachet préparation", slug: "parcel-soft", sku: "SVL-PAIL-S100",
      net_weight_grams: 100, shipping_weight_grams: 110, price_cents: 1750)
    @order.order_items.create!(product: soft, quantity: 1, unit_price_cents: 1750)
    no_network { post prepare_parcel_admin_order_path(@order), params: { weight_grams: "900" } }
    assert_response :success
    assert_select "dd", text: "Carton M"
    assert_select "dd", text: "900 g"
    assert_select "dd", text: "900 g (estimation prudente)"
    assert_select ".alert-warning", text: /Capacité à vérifier.*sans validation individuelle/
    assert_select ".alert-success", text: /Aucune étiquette créée/
  end

  test "missing product weight cannot be silently replaced by arbitrary total weight" do
    @product.update!(shipping_weight_grams: nil)
    no_network { post prepare_parcel_admin_order_path(@order), params: { weight_grams: "620" } }
    assert_response :unprocessable_entity
    assert_select ".alert-danger", text: /poids doit être un entier positif/
    assert_select "form[action=?]", prepare_parcel_admin_order_path(@order), count: 0
  end

  test "access and role are checked before local preparation and CSRF remains required" do
    sign_out users(:admin)
    post prepare_parcel_admin_order_path(@order), params: { weight_grams: "620" }
    assert_redirected_to new_user_session_path
    sign_in users(:customer)
    post prepare_parcel_admin_order_path(@order), params: { weight_grams: "620" }
    assert_response :forbidden
    sign_out users(:customer)
    admin = users(:admin)
    sign_in admin
    admin.update!(admin: false)
    post prepare_parcel_admin_order_path(@order), params: { weight_grams: "620" }
    assert_response :forbidden
    admin.update!(admin: true)
    previous = ActionController::Base.allow_forgery_protection
    begin
      ActionController::Base.allow_forgery_protection = true
      no_network { post prepare_parcel_admin_order_path(@order), params: { weight_grams: "620" } }
      assert_response :unprocessable_entity
    ensure
      ActionController::Base.allow_forgery_protection = previous
    end
  end

  test "unknown order is not found and no label creation route exists" do
    post prepare_parcel_admin_order_path(id: "missing"), params: { weight_grams: "620" }
    assert_response :not_found
    assert_raises(ActionController::RoutingError) do
      Rails.application.routes.recognize_path("/admin/orders/#{@order.id}/labels", method: :post)
    end
  end

  test "stored provider text is escaped" do
    record_delivery
    snapshot = @order.reload.delivery_snapshot.deep_dup
    snapshot["selection"]["service"]["name"] = "<script>alert('x')</script>"
    Order.where(id: @order.id).update_all(delivery_snapshot: snapshot)
    no_network { get admin_order_path(@order) }
    assert_select "script", text: "alert('x')", count: 0
    assert_includes response.body, "&lt;script&gt;"
  end

  private

  def record_delivery(mode: "relay", kind: "relay")
    # Server fixture only, not a public or administrator snapshot editing API.
    snapshot = { "selection" => { "mode" => mode, "test_data" => true,
      "recipient" => { "phone" => "0612345678" }, "service" => { "kind" => kind,
        "name" => "Point fictif", "reference" => "000042", "street" => "2 rue du Relais",
        "postcode" => "84000", "city" => "Ville fictive", "country_code" => "FR",
        "service_code" => "mondial_relay:synthetic" } } }
    Order.where(id: @order.id).update_all(delivery_snapshot: snapshot)
  end

  def no_network(&block)
    Delivery::HttpJson.stub(:new, ->(*) { flunk "Delivery transport forbidden" }) do
      Stripe::StripeClient.stub(:new, ->(*) { flunk "Stripe client forbidden" }, &block)
    end
  end
end
