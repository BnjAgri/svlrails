require "test_helper"
require "minitest/mock"
require_relative "../support/sendcloud_label_helpers"

class SendcloudLabelTest < ActiveSupport::TestCase
  include SendcloudLabelHelpers
  self.use_transactional_tests = false
  teardown { cleanup_label }
  setup { setup_label }

  test "paid order uses proposed weight exact option sender and stable reference" do
    original = @order.attributes
    no_label_network do
      shipment = create_label
      assert shipment.ready?
      body = @label_client.purchases.sole
      assert_equal "620", body.dig("parcels", 0, "weight", "value")
      assert_equal({ "length" => "24", "width" => "28", "height" => "5", "unit" => "cm" }, body.dig("parcels", 0, "dimensions"))
      assert_equal @option["code"], body.dig("ship_with", "properties", "shipping_option_code")
      assert_not body.fetch("ship_with").fetch("properties").key?("contract_id")
      assert_equal({ "sender_address_id" => 42 }, body["from_address"])
      assert_equal({ "id" => "000042" }, body["to_service_point"])
      assert_equal({ "mime_type" => "application/pdf", "dpi" => 72 }, body["label_details"])
      assert_equal @order.id.to_s, body["order_number"]
      assert_equal shipment.external_reference, body["external_reference_id"]
      assert_equal original, @order.reload.attributes
      assert_equal shipment.id, create_label(weight_grams: "900").id
      assert_equal 1, @label_client.purchases.size
    end
  end

  test "final action uses optional corrected weight without refresh" do
    no_label_network { create_label(weight_grams: "650") }
    assert_equal "650", @label_client.purchases.sole.dig("parcels", 0, "weight", "value")
    options = @requests.select { |request| request.uri.path == "/api/v3/shipping-options" }
    assert_equal "650", JSON.parse(options.sole.body).dig("parcels", 0, "weight", "value")
  end

  test "explicit confirmation and current administrator role are mandatory" do
    assert_delivery_error(:confirmation_required) { create_label(confirmation: nil) }
    assert_delivery_error(:forbidden) { create_label(administrator: users(:customer)) }
    admin = users(:admin)
    admin.update!(admin: false)
    assert_delivery_error(:forbidden) { create_label(administrator: admin) }
    assert_empty @label_client.purchases
  end

  test "unpaid cancelled and incident orders cannot buy" do
    %w[pending cancelled].each do |status|
      @order.update!(status: status)
      assert_delivery_error(:unpaid_order) { create_label }
    end
    @order.update!(status: :paid, paid_at: nil)
    assert_delivery_error(:unpaid_order) { create_label }
    @order.update!(paid_at: Time.current)
    @order.stripe_payment_incidents.create!(stripe_event_id: "evt_label", event_type: "test", checkout_session_id: "cs_label", amount_cents: 1, currency: "eur")
    assert_delivery_error(:unpaid_order) { create_label }
    assert_empty @label_client.purchases
  end

  test "invalid recipient mode and mobile refuse before purchase" do
    [ [ "recipient", "phone", "0100000000" ], [ "search_address", "country_code", "BE" ] ].each do |parent, field, value|
      original = @order.delivery_snapshot.deep_dup
      edit_label_selection { |selection| selection[parent][field] = value }
      assert_delivery_error(:invalid_recipient) { create_label }
      Order.where(id: @order.id).update_all(delivery_snapshot: original)
      @order.reload
    end
    @order.update!(customer_email: "invalid")
    assert_delivery_error(:invalid_recipient) { create_label }
    @order.update!(customer_email: "test@example.test")
    edit_label_selection { |selection| selection["mode"] = "home" }
    assert_delivery_error(:unsupported_mode) { create_label }
    assert_empty @label_client.purchases
  end

  test "invalid weight and manual packaging refuse without approval workflow" do
    assert_delivery_error(:invalid_parcel_weight) { create_label(weight_grams: "609") }
    assert_delivery_error(:invalid_parcel_weight) { create_label(weight_grams: [ "650" ]) }
    @product.update!(shipping_weight_grams: nil)
    assert_delivery_error(:manual_parcel) { create_label }
    assert_empty @label_client.purchases
  end

  test "validating broker is never promoted or eligible for purchase" do
    @contract["state"] = "validating"
    edit_label_selection { |selection| selection["service"]["sendcloud_contract"]["state"] = "validating" }
    assert_delivery_error(:contract_not_eligible) { no_label_network { create_label } }
    assert_equal "validating", @contract["state"]
    assert_empty @label_client.purchases
    assert_nil @order.reload.sendcloud_shipment
  end

  test "wrong contract changed contract unavailable relay and QR fail closed" do
    @contract["type"] = "direct"
    assert_delivery_error(:service_unavailable) { create_label }
    @contract["type"] = "broker"
    edit_label_selection { |selection| selection["service"]["sendcloud_contract"]["id"] = 999 }
    assert_delivery_error(:changed_service) { create_label }
    edit_label_selection { |selection| selection["service"]["sendcloud_contract"]["id"] = 123 }
    @point["is_expired"] = true
    assert_delivery_error(:service_unavailable) { create_label }
    @point["is_expired"] = false
    @option["functionalities"]["labelless"] = true
    assert_delivery_error(:service_unavailable) { create_label }
    assert_empty @label_client.purchases
  end

  test "oversize incomplete limits and unknown required fields refuse" do
    @option["max_dimensions"]["height"] = "1"
    assert_delivery_error(:service_unavailable) { create_label }
    @option["max_dimensions"]["height"] = "0"
    assert_delivery_error(:manual_dimensions) { create_label }
    @option["max_dimensions"]["height"] = "38"
    @option["requirements"]["fields"] = [ "unknown_requirement" ]
    assert_delivery_error(:service_unavailable) { create_label }
    assert_empty @label_client.purchases
  end

  test "sender inactive missing configuration and unaccepted terms refuse" do
    @label_client.sender["is_active"] = false
    assert_delivery_error(:invalid_sender) { create_label }
    @label_client.sender["is_active"] = true
    @label_service.instance_variable_set(:@terms_reference, nil)
    assert_delivery_error(:not_configured) { create_label }
    @label_service.instance_variable_set(:@terms_reference, "SYNTHETIC")
    @configuration.instance_variable_set(:@secret_key, nil)
    assert_delivery_error(:not_configured) { create_label }
    assert_empty @label_client.purchases
  end

  test "timeout after possible purchase reconciles with GET only and original payload" do
    @label_client.error = Timeout::Error.new
    assert_delivery_error(:uncertain) { create_label(weight_grams: "650") }
    intent = @order.reload.sendcloud_shipment
    assert_equal "uncertain", intent.status
    @label_client.error = nil
    no_label_network { assert create_label(weight_grams: "700").ready? }
    assert_equal 1, @label_client.purchases.size
    assert_equal "650", intent.reload.request_payload.dig("body", "parcels", 0, "weight", "value")
    assert_equal [ "shipments", { external_reference_id: intent.external_reference, page_size: 2 } ], @label_client.reads.last
  end

  test "missing ambiguous mismatched or paginated reconciliation never retries purchase" do
    @label_client.error = IOError.new
    assert_delivery_error(:uncertain) { create_label }
    [ [], [ @label_client.data, @label_client.data ], [ @label_client.data.merge("external_reference_id" => "other") ] ].each do |listing|
      @label_client.listing = listing
      assert_delivery_error(:uncertain) { create_label }
    end
    @label_client.listing = [ @label_client.data ]
    @label_client.link = '<https://panel.sendcloud.sc/api/v3/shipments?cursor=opaque>; rel="next"'
    assert_delivery_error(:uncertain) { create_label }
    assert_equal 1, @label_client.purchases.size
  end

  test "provider errors leave durable intent and no blind retry" do
    @label_client.on_create = -> { raise Delivery::Preparation::Error.new("Fournisseur indisponible", code: :upstream_error) }
    assert_delivery_error(:upstream_error) { create_label }
    assert_equal "uncertain", @order.reload.sendcloud_shipment.status
    @label_client.listing = []
    assert_delivery_error(:uncertain) { create_label }
    assert_equal 1, @label_client.purchases.size
  end

  test "partial failed announcement cannot be presented as ready" do
    @label_client.on_create = -> { @label_client.data["errors"] = [ { "code" => "carrier_error" } ] }
    assert_delivery_error(:uncertain) { create_label }
    assert_equal "uncertain", @order.reload.sendcloud_shipment.status
  end

  test "PDF retrieval and redownload use saved parcel only never private document URL" do
    no_label_network do
      create_label
      %w[A4 A6 A4].each do |size|
        assert_equal @label_client.pdf, @label_service.download!(order: @order, administrator: users(:admin), paper_size: size)
      end
      assert_equal 1, @label_client.purchases.size
      assert_equal %w[A4 A6 A4], @label_client.documents.map { |entry| entry.last[:paper_size] }
      @label_client.pdf = "<html>not PDF</html>"
      assert_delivery_error(:invalid_document) { @label_service.download!(order: @order, administrator: users(:admin), paper_size: "A4") }
      assert_delivery_error(:invalid_document) { @label_service.download!(order: @order, administrator: users(:admin), paper_size: "../etc") }
    end
  end

  test "outer SQL transaction refuses before any injected HTTP call" do
    Order.transaction do
      assert_delivery_error(:sql_transaction) { create_label }
      assert_empty @label_client.purchases
      assert_empty @label_client.reads
    end
  end

  test "concurrent double click sees committed intent and never issues a second purchase" do
    entered, release = Queue.new, Queue.new
    @label_client.on_create = lambda do
      entered << Order.connection.select_value("SELECT pg_backend_pid()")
      release.pop
    end
    worker = Thread.new do
      Order.connection_pool.with_connection { create_label }
    end
    pid = Timeout.timeout(5) { entered.pop }
    assert_not_equal pid, Order.connection.select_value("SELECT pg_backend_pid()")
    assert_equal "uncertain", SendcloudShipment.find_by!(order: @order).status
    assert_delivery_error(:busy) { create_label }
    assert_equal 1, @label_client.purchases.size
    release << true
    assert worker.join(5)
    assert worker.value.ready?
    assert_equal worker.value.id, create_label.id
    assert_equal 1, @label_client.purchases.size
  ensure
    release << true
    worker&.join(5)
  end

  test "provider normalization of measurement and enriched service point preserves identity" do
    @label_client.on_create = lambda do
      parcel = @label_client.data.fetch("parcels").sole
      parcel["weight"] = { "value" => "0.620", "unit" => "kg" }
      parcel["dimensions"] = { "length" => "28.00", "width" => "24.00", "height" => "5.00", "unit" => "cm" }
      @label_client.data["to_service_point"]["carrier_service_point_id"] = "MR-000042"
      @label_client.data["ship_with"]["properties"]["contract_id"] = 123
    end
    assert create_label.ready?
  end

  test "development and production refuse already constructed capability and factory" do
    %w[development production].each do |env|
      Rails.stub(:env, ActiveSupport::StringInquirer.new(env)) do
        assert_raises(Delivery::SendcloudLabel::Closed) { create_label }
        assert_raises(Delivery::SendcloudLabel::Closed) { @label_service.download!(order: @order, administrator: users(:admin), paper_size: "A4") }
        assert_raises(Delivery::SendcloudLabel::Closed) { Delivery::SendcloudLabel.for_test(configuration: nil, client: nil, points: nil, shipping: nil, resolver: nil, sender_id: 42, terms_reference: "test") }
      end
    end
    assert_empty @label_client.purchases
    assert_empty @label_client.reads
    assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckoutAccess.public! }
  end
end
