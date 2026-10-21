require "securerandom"

module SendcloudHttpFakes
  class Response
    attr_reader :code

    def initialize(body = nil, status: 200, headers: {}, **fields)
      body = fields if fields.any?
      @body = body.is_a?(String) ? body : JSON.generate(body)
      @code = status.to_s
      @headers = { "content-type" => "application/json" }.merge(headers)
    end

    def [](name)
      @headers[name]
    end

    def read_body
      @body.bytes.each_slice(4096) { |slice| yield slice.pack("C*") }
    end
  end

  class Connection
    attr_accessor :use_ssl, :verify_mode, :open_timeout, :read_timeout, :write_timeout, :max_retries

    def initialize(handler)
      @handler = handler
    end

    def request(request)
      result = @handler.call(request)
      raise result if result.is_a?(Exception)
      yield result
    end
  end

  def configure_http_fakes(**parcel_overrides)
    # Random synthetic credentials exist in memory only; never real account keys.
    @public_key, @secret_key = SecureRandom.hex(16), SecureRandom.hex(32)
    @configuration = Delivery::SendcloudConfiguration.new(public_key: @public_key, secret_key: @secret_key,
      **{ shipping_option_code: "mondial_relay:test-relay", contract_id: "123", weight_grams: "800",
        length_cm: "30", width_cm: "20", height_cm: "15", sender_street: "3 rue Fictive",
        sender_postcode: "84000", sender_city: "Ville de test", parcel_validation_reference: "synthetic-test-only" }.merge(parcel_overrides))
    @handlers, @requests, @connections = {}, [], []
    @factory = lambda do |uri|
      connection = Connection.new(lambda do |request|
        @requests << request
        handler = @handlers.fetch([ request.method, uri.host, uri.path ]) { raise "Unexpected HTTP endpoint" }
        handler.call(request)
      end)
      @connections << connection
      connection
    end
    @points = Delivery::HttpJson.new(service: :points, authorization: @configuration.authorization, http_factory: @factory)
    @shipping = Delivery::HttpJson.new(service: :shipping, authorization: @configuration.authorization, http_factory: @factory)
    @geo = Delivery::HttpJson.new(service: :addresses, http_factory: @factory)
    @resolver = Delivery::IgnAddressResolver.new(http: @geo)
    @provider = Delivery::SendcloudRelay.new(configuration: @configuration, resolver: @resolver, points: @points, shipping: @shipping)
    @request = Delivery::Request.new(mode: "relay", first_name: "Alice", last_name: "Test", phone: "0600000000",
      country_code: "FR", street: "1 rue Fictive", postcode: "84000", city: "Ville de test")
    @owner = "a" * 64
    @point = { "id" => "000042", "carrier_service_point_id" => "MR-000042", "name" => "Relais fictif HTTP", "carrier" => { "code" => "mondial_relay" },
      "general_shop_type" => "servicepoint", "address" => { "street" => "rue Fictive", "house_number" => "2",
        "postal_code" => "84000", "city" => "Ville de test", "country_code" => "FR" },
      "is_expired" => false, "is_open_tomorrow" => true, "next_open_at" => nil }
    @option = { "code" => "mondial_relay:test-relay", "carrier" => { "code" => "mondial_relay" },
      "contract" => { "id" => 123 }, "requirements" => { "is_service_point_required" => true },
      "weight" => { "min" => { "value" => "0.001", "unit" => "kg" }, "max" => { "value" => "1.001", "unit" => "kg" } } }
    @contract = { "id" => 123, "carrier" => { "code" => "mondial_relay" }, "country_code" => "FR", "type" => "direct", "state" => "active" }
    @contracts = nil
    @handlers[[ "GET", "data.geopf.fr", "/geocodage/search" ]] = lambda do |request|
      query = URI.decode_www_form(request.uri.query).to_h.fetch("q")
      street = query.start_with?("2 ") ? "2 rue Fictive" : "1 rue Fictive"
      Response.new(geocoded(street))
    end
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points" ]] = ->(*) { Response.new(listing) }
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points/000042" ]] = ->(*) { Response.new("data" => @point) }
    @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/service-points/000042/check-availability" ]] = ->(*) { Response.new("data" => { "is_available" => true }) }
    @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/shipping-options" ]] = ->(*) { Response.new("data" => [ @option ]) }
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = ->(*) { Response.new("data" => @contracts || [ @contract ]) }
    @preparation = Delivery::Preparation.new(address_resolver: @provider, relay_provider: @provider,
      home_provider: Delivery::SendcloudRelay::UnverifiedHome.new)
  end

  def listing
    { "data" => { "results" => [ @point ], "geocoding" => { "status" => "matched", "precision" => "street" } } }
  end

  def geocoded(street = "1 rue Fictive", department: "84")
    { "type" => "FeatureCollection", "features" => [ { "type" => "Feature", "properties" => {
      "type" => "housenumber", "score" => 0.99, "id" => "#{department}001_0001_#{street[0]}", "name" => street,
      "citycode" => "#{department}001", "postcode" => "84000", "city" => "Ville de test", "context" => "#{department}, Département fictif" } } ] }
  end

  def assert_delivery_error(code, &block)
    error = assert_raises(Delivery::Preparation::Error, &block)
    assert_equal code, error.code
    error
  end
end
