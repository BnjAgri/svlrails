require_relative "sendcloud_http_fakes"

raise "Rails test only" unless Rails.env.test?

module SendcloudLabelHelpers
  include SendcloudHttpFakes

  class Client
    attr_accessor :error, :on_create, :data, :listing, :sender, :pdf, :content_type, :link
    attr_reader :purchases, :reads, :documents

    def initialize
      @purchases, @reads, @documents = [], [], []
      @sender = { "id" => 42, "is_active" => true, "country_code" => "FR", "name" => "Expéditeur fictif",
        "address_line_1" => "3 rue Fictive", "postal_code" => "84000", "city" => "Ville de test",
        "email" => "sender@example.test", "phone_number" => "0600000000" }
      @pdf = "%PDF-1.4\nsynthetic label\n%%EOF\n"
      @content_type = "application/pdf"
    end

    def post(path, payload)
      raise "Rails test only" unless Rails.env.test?
      raise "Wrong endpoint" unless path == "shipments/announce"
      raise "HTTP under SQL transaction" if Order.connection.transaction_open?
      @purchases << payload.deep_dup
      @data = payload.deep_dup.merge("id" => "synthetic-shipment-42", "errors" => [])
      @data["parcels"].sole.merge!("id" => 4242, "status" => { "code" => "READY_TO_SEND" },
        "documents" => [ { "type" => "label", "size" => "a6", "link" => "https://untrusted.example/ignored" } ])
      on_create&.call
      raise error if error
      { "data" => @data }
    end

    def get(path, params)
      raise "Rails test only" unless Rails.env.test?
      raise "HTTP under SQL transaction" if Order.connection.transaction_open?
      @reads << [ path, params ]
      case path
      when "addresses/sender-addresses" then { "data" => [ sender ] }
      when "shipments"
        yield link if block_given?
        { "data" => listing || [ data ].compact }
      else raise "Wrong endpoint"
      end
    end

    def document(path, params, accept:)
      raise "Rails test only" unless Rails.env.test?
      raise "Wrong PDF request" unless path == "parcels/4242/documents/label" && params[:dpi] == 72 && accept == "application/pdf"
      @documents << [ path, params ]
      { status: 200, body: pdf, content_type: content_type }
    end
  end

  def setup_label
    code = "mondial_relay:locker_delivery,dualapi"
    configure_http_fakes(contract_mode: "sendcloud", contract_id: "", shipping_option_code: code)
    @option["code"] = code
    @contract.merge!("type" => "broker", "state" => "active")
    @option.merge!("functionalities" => { "direct_contract_only" => false, "labelless" => false, "last_mile" => "locker" },
      "max_dimensions" => { "length" => "64", "width" => "40", "height" => "38", "unit" => "cm" })
    @option["requirements"]["fields"] = [ "to_email" ]
    @point["general_shop_type"] = "locker"
    @label_client = Client.new
    @label_service = Delivery::SendcloudLabel.for_test(configuration: @configuration, client: @label_client,
      points: @points, shipping: @shipping, resolver: @resolver, sender_id: 42, terms_reference: "SYNTHETIC-TERMS-ONLY")
    @order = Order.create!(orders(:guest).attributes.except("id", "created_at", "updated_at").merge("id" => SecureRandom.random_number(1 << 50)))
    @order.update!(status: :paid, paid_at: Time.current, shipping_address: "1 rue Fictive", shipping_postcode: "84000", shipping_city: "Ville de test")
    @product = Product.create!(name: "Duo étiquette", slug: "label-pot", sku: "SVL-PAIL-P250",
      net_weight_grams: 250, shipping_weight_grams: 300, price_cents: 3950)
    @order.order_items.create!(product: @product, quantity: 2, unit_price_cents: 3950)
    choices = @preparation.search(@request, owner: @owner)
    selection = @preparation.select(@request, token: choices.fetch("choices").sole.fetch("selection_token"), owner: @owner)
    snapshot = { "selection" => selection }
    @requests.clear
    Order.where(id: @order.id).update_all(delivery_snapshot: snapshot)
    @order.reload
  end

  def cleanup_label
    if @order&.persisted?
      StripePaymentIncident.where(order_id: @order.id).delete_all
      SendcloudShipment.where(order_id: @order.id).delete_all
      OrderItem.where(order_id: @order.id).delete_all
      @order.reload.destroy!
    end
    @product&.destroy!
    User.where(admin: false, email: "admin@example.com").update_all(admin: true)
  end

  def create_label(**arguments)
    @label_service.create!(order: @order, administrator: users(:admin), confirmation: "1", **arguments)
  end

  def edit_label_selection
    snapshot = @order.reload.delivery_snapshot.deep_dup
    yield snapshot.fetch("selection")
    Order.where(id: @order.id).update_all(delivery_snapshot: snapshot)
    @order.reload
  end

  def no_label_network(&block)
    Net::HTTP.stub(:new, ->(*) { flunk "Real HTTP forbidden" }) do
      Stripe::StripeClient.stub(:new, ->(*) { flunk "Stripe forbidden" }, &block)
    end
  end
end
