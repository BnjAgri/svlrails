require_relative "commercial_checkout_helpers"
require_relative "sendcloud_http_fakes"

module DeliveryCheckout22e1Helpers
  include CommercialCheckoutHelpers
  include SendcloudHttpFakes

  def setup_delivery_checkout
    setup_commercial_checkout
    @catalogue = YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml")).to_h do |attributes|
      product = Product.create!(attributes.merge("active" => true))
      @products << product
      [ product.sku, product ]
    end
    configure_http_fakes(contract_mode: "sendcloud", contract_id: nil)
    @parcels = Delivery::CartParcelProfiles.new(configuration: @configuration)
    @home_available = true
    @handlers[[ "GET", "data.geopf.fr", "/geocodage/search" ]] = lambda do |request|
      params = URI.decode_www_form(request.uri.query).to_h
      street = params.fetch("q").start_with?("2 ") ? "2 rue Fictive" : "1 rue Fictive"
      data = geocoded(street, department: @department)
      data.fetch("features").sole.fetch("properties")["postcode"] = params.fetch("postcode")
      SendcloudHttpFakes::Response.new(data)
    end
    @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/shipping-options" ]] = lambda do |request|
      body = JSON.parse(request.body)
      home = body.fetch("shipping_option_code").include?("home_domestic")
      option = @option.deep_merge("code" => body.fetch("shipping_option_code"), "contract" => nil,
        "requirements" => { "is_service_point_required" => !home, "fields" => %w[to_email to_telephone length width height] },
        "functionalities" => { "direct_contract_only" => false, "last_mile" => home ? "home_delivery" : "service_point", "returns" => false },
        "weight" => { "min" => { "value" => "1", "unit" => "g" }, "max" => { "value" => "25001", "unit" => "g" } },
        "max_dimensions" => { "length" => home ? "64" : "120", "width" => "40", "height" => "38", "unit" => "cm" })
      option = option.deep_merge(@option_overrides || {})
      SendcloudHttpFakes::Response.new("data" => home && !@home_available ? [] : [ option ])
    end
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/integrations" ]] = ->(*) { SendcloudHttpFakes::Response.new("data" => [ { "id" => 7001, "type" => "api" } ]) }
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/orders" ]] = ->(*) { SendcloudHttpFakes::Response.new("data" => []) }
    @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/orders" ]] = lambda do |request|
      @export = JSON.parse(request.body).sole
      SendcloudHttpFakes::Response.new({ "data" => [ @export.slice("order_id", "order_number").merge("id" => 424242) ] }, status: 201)
    end
    destination("84")
    basket("SVL-PAIL-P250" => 2)
  end

  def destination(department, mode: "relay", locker: false)
    @department = department
    postcode = { "84" => "84000", "2A" => "20000", "2B" => "20200" }.fetch(department)
    @request = Delivery::Request.new(DeliveryFakes.attributes.merge(mode: mode, postcode: postcode))
    @point["address"]["postal_code"] = postcode
    @point["general_shop_type"] = locker ? "locker" : "servicepoint"
  end

  def basket(contents)
    @browser = { cart: {}, checkout_owner_token: SecureRandom.hex(32) }
    @browser_sessions << @browser
    contents.each { |sku, quantity| SessionCart.new(@browser).add(@catalogue.fetch(sku).id, quantity) }
  end

  def preparation_for(profile)
    provider = Delivery::SendcloudRelay.new(configuration: profile.configuration, resolver: @resolver,
      points: @points, shipping: @shipping)
    Delivery::Preparation.new(address_resolver: provider, relay_provider: provider, home_provider: Delivery::SendcloudRelay::Home.new(provider))
  end

  def token(browser = @browser)
    lines = Product.where(id: browser.fetch(:cart).keys).map do |product|
      { "sku" => product.sku, "quantity" => browser.fetch(:cart).fetch(product.id.to_s),
        "net_weight_grams" => product.net_weight_grams, "shipping_weight_grams" => product.shipping_weight_grams }
    end
    preparation_for(@parcels.for_lines!(lines)).search(@request,
      owner: CheckoutAttempt.session_digest(browser)).fetch("choices").sole.fetch("selection_token")
  end

  def checkout(browser = @browser, **overrides)
    CommercialCheckout.for_test(**{ session: browser, email: "guest@example.test", settings: stripe_settings,
      parcels: @parcels, delivery_factory: method(:preparation_for), client: @client }.merge(overrides))
  end

  def paid_import
    checkout.pay!
    webhook
    http = Delivery::HttpJson.new(service: :orders, authorization: @configuration.authorization, http_factory: @factory)
    Delivery::SendcloudOrders.new(http: http).import!(order: @order, administrator: users(:admin))
    @export
  end
end
