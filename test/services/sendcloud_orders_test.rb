require "test_helper"
require "minitest/mock"
require_relative "../support/sendcloud_orders_helpers"

class SendcloudOrdersTest < ActiveSupport::TestCase
  include SendcloudOrdersHelpers
  self.use_transactional_tests = false
  setup { setup_sendcloud_orders }
  teardown { cleanup_sendcloud_orders }

  test "paid order exports snapshots exact relay and corrected indicative parcel through Orders only" do
    original = @order.attributes.except("sendcloud_order_id", "sendcloud_integration_id", "updated_at")
    no_orders_network do
      assert_equal 424242, import_sendcloud_order(weight_grams: "650")
      assert_equal 424242, @order.reload.sendcloud_order_id
      assert_equal 7001, @order.sendcloud_integration_id
      body = JSON.parse(@orders_requests.find { |request| request.method == "POST" }.body).sole
      assert_equal "svlrails:#{@order.id}", body["order_id"]
      assert_equal @order.id.to_s, body["order_number"]
      assert_equal 7001, body.dig("order_details", "integration", "id")
      assert_equal({ "id" => "000042" }, body["service_point_details"])
      assert_equal({ "value" => 650, "unit" => "g" }, body.dig("shipping_details", "measurement", "weight"))
      assert_equal({ "length" => 24.0, "width" => 28.0, "height" => 5.0, "unit" => "cm" }, body.dig("shipping_details", "measurement", "dimension"))
      assert_equal({ "value" => 82.9, "currency" => "EUR" }, body.dig("payment_details", "total_price"))
      assert_equal "Produit de test Orders", body.dig("order_details", "order_items").sole["name"]
      assert_nil body["ship_with"]
      assert_nil body["parcels"]
      assert_equal original, @order.reload.attributes.except("sendcloud_order_id", "sendcloud_integration_id", "updated_at")
    end
  end

  test "ordinary duplicate click returns saved ID without overwriting manual Sendcloud corrections" do
    import_sendcloud_order
    @remote["shipping_address"]["city"] = "Correction manuelle"
    @orders_requests.clear
    assert_equal 424242, import_sendcloud_order(weight_grams: "700")
    assert_empty @orders_requests
    assert_equal "Correction manuelle", @remote.dig("shipping_address", "city")
  end

  test "timeout keeps integration and reconciles exact original reference without second POST" do
    @import_error = Net::ReadTimeout.new
    assert_delivery_error(:network_error) { import_sendcloud_order }
    assert_nil @order.reload.sendcloud_order_id
    assert_equal 7001, @order.sendcloud_integration_id
    @integrations = [ { "id" => 9999, "type" => "api" } ]
    @import_error = nil
    assert_equal 424242, import_sendcloud_order
    assert_equal 1, @orders_requests.count { |request| request.method == "POST" }
    assert_equal "7001", URI.decode_www_form(@orders_requests.last.uri.query).to_h["integration"]
  end

  test "unpaid cancelled missing paid date and financial incident refuse before HTTP" do
    %w[pending cancelled].each do |state|
      @order.update!(status: state)
      assert_delivery_error(:unpaid_order) { import_sendcloud_order }
    end
    @order.update!(status: :paid, paid_at: nil)
    assert_delivery_error(:unpaid_order) { import_sendcloud_order }
    @order.update!(paid_at: Time.current)
    @order.stripe_payment_incidents.create!(stripe_event_id: "evt_orders_test", event_type: "test", checkout_session_id: "cs_orders_test", currency: "eur", amount_cents: 1)
    assert_delivery_error(:unpaid_order) { import_sendcloud_order }
    assert_empty @orders_requests
  end

  test "recipient relay and invalid weight refuse while manual packaging does not block import" do
    assert_delivery_error(:invalid_parcel_weight) { import_sendcloud_order(weight_grams: "1") }
    @order.update!(customer_email: "invalid")
    assert_delivery_error(:invalid_recipient) { import_sendcloud_order }
    @order.update!(customer_email: "customer@example.test")
    @product.update!(shipping_weight_grams: nil)
    assert_equal 424242, import_sendcloud_order
    assert_nil @remote.dig("shipping_details", "measurement", "weight")
  end

  test "ambiguous integration refuses without inventing a contract or integration" do
    @integrations << { "id" => 7002, "type" => "api" }
    assert_delivery_error(:not_configured) { import_sendcloud_order }
    assert_nil @order.reload.sendcloud_integration_id
    assert_equal 0, @orders_requests.count { |request| request.method == "POST" }
  end

  test "status starts from saved Sendcloud ID and leaves all Rails attributes untouched" do
    import_sendcloud_order
    before = @order.reload.attributes
    @orders_requests.clear
    no_orders_network do
      result = sendcloud_status
      assert_equal "Importée", result[:label]
      assert_equal [ "/api/v3/orders/424242", "/api/v3/shipments" ], @orders_requests.map { |request| request.uri.path }
      query = URI.decode_www_form(@orders_requests.last.uri.query).to_h
      assert_equal "7001", query["integration_id"]
      assert_equal @order.id.to_s, query["order_number"]
      assert @orders_requests.all? { |request| request.method == "GET" }
      assert_equal before, @order.reload.attributes
    end
  end

  test "label generation carrier pickup transit collection delivery and return remain distinct" do
    import_sendcloud_order
    expected = { "READY_TO_SEND" => "Étiquette créée", "ANNOUNCED_UNCOLLECTED" => "Étiquette créée", "PICKED_UP_BY_DRIVER" => "Expédiée",
      "SHIPMENT_ON_ROUTE" => "En transit", "AWAITING_CUSTOMER_PICKUP" => "À retirer", "DELIVERED" => "Livrée", "COLLECTED_BY_CUSTOMER" => "Livrée",
      "RETURNED_TO_SENDER" => "Retour à l’expéditeur", "EXCEPTION" => "Incident", "ADDRESS_INVALID" => "Incident — adresse invalide" }
    expected.each do |code, label|
      @shipments = [ labeled_shipment(code: code) ]
      assert_equal label, sendcloud_status[:label], code
    end
    assert @order.reload.paid?
    assert_nil @order.sent_at
    assert_nil @order.completed_at
  end

  test "missing unknown malformed multiple or paginated responses never invent a logistics status" do
    assert_equal "Suivi indisponible", sendcloud_status[:label]
    assert_empty @orders_requests
    import_sendcloud_order
    [ "UNKNOWN", "NO_LABEL", "ANNOUNCING", "UNRECOGNIZED" ].each do |code|
      @shipments = [ labeled_shipment(code: code) ]
      assert_equal "Suivi indisponible", sendcloud_status[:label]
    end
    label = labeled_shipment
    label["parcels"].sole["documents"] = []
    @shipments = [ label ]
    assert_equal "Suivi indisponible", sendcloud_status[:label]
    @shipments = [ labeled_shipment, labeled_shipment ]
    assert_equal "Suivi indisponible", sendcloud_status[:label]
    @shipments = [ labeled_shipment ]
    @shipments_link = '<https://panel.sendcloud.sc/api/v3/shipments?cursor=opaque>; rel="next"'
    assert_equal "Suivi indisponible", sendcloud_status[:label]
    @shipments_link = nil
    @remote["order_id"] = "another-order"
    assert_equal "Suivi indisponible", sendcloud_status[:label]
  end

  test "current administrator and no outer SQL transaction required for import" do
    assert_delivery_error(:forbidden) { import_sendcloud_order(administrator: users(:customer)) }
    Order.transaction { assert_delivery_error(:sql_transaction) { import_sendcloud_order } }
    assert_empty @orders_requests
  end

  test "Orders transport forbids all label shipment tracking registration and arbitrary URL writes" do
    no_orders_network do
      %w[shipments/announce shipments orders/create-label-sync orders/create-label-async parcels/tracking contracts labels].each do |path|
        assert_delivery_error(:invalid_request) { @orders_http.post(path) }
      end
      %w[../orders https://other.invalid/orders //other.invalid orders/0 orders/424242?x=1 parcels/tracking/123].each do |path|
        assert_delivery_error(:invalid_request) { @orders_http.get(path) }
      end
    end
    assert_empty @orders_requests
  end

  test "incomplete import acknowledgement stays recoverable and tracking failures remain unavailable" do
    @orders_http.stub(:post, { "data" => [] }) do
      assert_delivery_error(:invalid_response) { import_sendcloud_order }
    end
    assert_nil @order.reload.sendcloud_order_id
    assert_equal 7001, @order.sendcloud_integration_id
    import_sendcloud_order
    failure = ->(*) { raise Delivery::Preparation::Error.new("Erreur fournisseur", code: :network_error) }
    @orders_http.stub(:get, failure) do
      assert_equal "Suivi indisponible", sendcloud_status[:label]
    end
    assert @order.reload.paid?
  end

  test "home keeps recorded mode without relay and missing historical mode is not inferred" do
    snapshot = @order.delivery_snapshot.deep_dup
    snapshot["selection"]["mode"] = "home"
    snapshot["selection"]["service"]["kind"] = "home"
    Order.where(id: @order.id).update_all(delivery_snapshot: snapshot)
    assert_delivery_error(:incomplete_order) { import_sendcloud_order }
    assert_empty @orders_requests
    snapshot["selection"]["service"]["service_code"] = Delivery::SendcloudConfiguration::HOME_OPTION
    Order.where(id: @order.id).update_all(delivery_snapshot: snapshot)
    import_sendcloud_order
    assert_equal "Mondial Relay Domicile", @remote.dig("shipping_details", "delivery_indicator")
    assert_nil @remote["service_point_details"]
    @order.update!(sendcloud_order_id: nil)
    snapshot["selection"].delete("mode")
    Order.where(id: @order.id).update_all(delivery_snapshot: snapshot)
    assert_delivery_error(:invalid_recipient) { import_sendcloud_order }
  end

  test "real concurrent double click issues one import using existing PostgreSQL lock" do
    entered, release = Queue.new, Queue.new
    @on_import = -> { entered << true; release.pop }
    worker = Thread.new { Order.connection_pool.with_connection { import_sendcloud_order } }
    Timeout.timeout(5) { entered.pop }
    assert_delivery_error(:busy) { import_sendcloud_order }
    release << true
    assert worker.join(5)
    assert_equal 424242, worker.value
    assert_equal 424242, import_sendcloud_order
    assert_equal 1, @orders_requests.count { |request| request.method == "POST" }
  ensure
    release << true
    worker&.join(5)
  end
end
