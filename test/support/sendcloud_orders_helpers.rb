require_relative "sendcloud_http_fakes"

module SendcloudOrdersHelpers
  include SendcloudHttpFakes

  def setup_sendcloud_orders
    @order = Order.create!(orders(:guest).attributes.except("id", "created_at", "updated_at").merge("id" => SecureRandom.random_number(1 << 50), "status" => "paid", "paid_at" => Time.current))
    @product = Product.create!(name: "Produit de test Orders", slug: "sendcloud-orders-pot", sku: "SVL-PAIL-P250", net_weight_grams: 250,
      shipping_weight_grams: 300, price_cents: 3950)
    @order.order_items.create!(product: @product, quantity: 2, unit_price_cents: 3950)
    @order.update!(subtotal_cents: 7900, shipping_cents: 390, total_cents: 8290)
    snapshot = { "selection" => { "mode" => "relay", "search_address" => { "country_code" => "FR" }, "recipient" => { "phone" => "0600000000" },
      "service" => { "kind" => "relay", "reference" => "000042", "name" => "Relais fictif", "service_code" => "mondial_relay:synthetic" } } }
    Order.where(id: @order.id).update_all(delivery_snapshot: snapshot)
    @order.reload
    @remote = nil
    @shipments = []
    @integrations = [ { "id" => 7001, "type" => "api" } ]
    @orders_requests = []
    @import_error = nil
    @on_import = nil
    @shipments_link = nil
    @orders_http = Delivery::HttpJson.new(service: :orders, authorization: "Basic SYNTHETIC-ONLY", http_factory: lambda do |uri|
      SendcloudHttpFakes::Connection.new(lambda do |request|
        @orders_requests << request
        case [ request.method, uri.path ]
        when [ "GET", "/api/v3/integrations" ]
          SendcloudHttpFakes::Response.new("data" => @integrations)
        when [ "GET", "/api/v3/orders" ]
          SendcloudHttpFakes::Response.new("data" => @remote ? [ @remote.merge("id" => "424242") ] : [])
        when [ "POST", "/api/v3/orders" ]
          body = JSON.parse(request.body)
          raise "One order only" unless body.one?
          @remote = body.sole.merge("id" => 424242)
          @on_import&.call
          raise @import_error if @import_error
          SendcloudHttpFakes::Response.new({ "data" => [ @remote.slice("id", "order_id", "order_number") ] }, status: 201)
        when [ "GET", "/api/v3/orders/424242" ]
          SendcloudHttpFakes::Response.new("data" => @remote&.merge("id" => "424242"))
        when [ "GET", "/api/v3/shipments" ]
          SendcloudHttpFakes::Response.new({ "data" => @shipments }, headers: @shipments_link ? { "link" => @shipments_link } : {})
        else
          raise "Unexpected Sendcloud request"
        end
      end)
    end)
    @orders_service = Delivery::SendcloudOrders.new(http: @orders_http)
  end

  def cleanup_sendcloud_orders
    if @order&.persisted?
      StripePaymentIncident.where(order_id: @order.id).delete_all
      OrderShippingHold.where(order_id: @order.id).delete_all
      OrderItem.where(order_id: @order.id).delete_all
      @order.reload.destroy!
    end
    @product&.destroy!
    User.where(email: "admin@example.com").update_all(admin: true)
  end

  def import_sendcloud_order(**overrides)
    @orders_service.import!(order: @order, administrator: users(:admin), **overrides)
  end

  def sendcloud_status(**overrides)
    @orders_service.status(order: @order, administrator: users(:admin), **overrides)
  end

  def labeled_shipment(code: "READY_TO_SEND")
    { "id" => "synthetic-shipment", "order_number" => @order.id.to_s, "errors" => [], "parcels" => [ {
      "id" => 8001, "status" => { "code" => code, "message" => "Synthetic status" }, "announced_at" => Time.current.iso8601,
      "documents" => [ { "document_type" => "label", "link" => "https://untrusted.invalid/private" } ], "tracking_number" => "SYNTHETIC" } ] }
  end

  def no_orders_network(&block)
    Net::HTTP.stub(:new, ->(*) { flunk "Real HTTP forbidden" }) do
      Stripe::StripeClient.stub(:new, ->(*) { flunk "Stripe forbidden" }, &block)
    end
  end

  def with_orders_ui
    Delivery::SendcloudOrders.stub(:build, @orders_service) { yield }
  end
end
