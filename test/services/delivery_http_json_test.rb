require "test_helper"
require_relative "../support/sendcloud_http_fakes"

class DeliveryHttpJsonTest < ActiveSupport::TestCase
  include SendcloudHttpFakes
  self.use_transactional_tests = false

  setup { configure_http_fakes }

  test "unsupported hosts paths redirects and shipment mutations cannot be requested" do
    %w[../shipments //other.example.test https://other.example.test labels shipments parcels orders service-points/42/check-availability].each do |path|
      assert_delivery_error(:invalid_request) { @points.get(path) }
    end
    %w[service-points shipments labels].each do |path|
      assert_delivery_error(:invalid_request) { @points.post(path) }
    end
    assert_delivery_error(:invalid_request) { @shipping.get("shipping-options") }
    assert_raises(ArgumentError) { Delivery::HttpJson.new(service: :addresses, authorization: @configuration.authorization) }
    assert_empty @requests
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points" ]] = ->(*) { Response.new("redirect", status: 302, headers: { "location" => "https://other.example.test" }) }
    assert_delivery_error(:invalid_response) { @points.get("service-points") }
    assert_equal 1, @requests.size
  end

  test "timeout TLS network errors and malformed JSON remove sensitive exception causes" do
    [ Net::OpenTimeout.new(@secret_key), Net::ReadTimeout.new(@secret_key), IOError.new(@secret_key),
      SocketError.new(@secret_key), OpenSSL::SSL::SSLError.new(@secret_key) ].each do |failure|
      @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points" ]] = ->(*) { failure }
      error = assert_delivery_error(:network_error) { @points.get("service-points") }
      assert_nil error.cause
      assert_not_includes error.full_message, @secret_key
    end
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points" ]] = ->(*) { Response.new(@secret_key) }
    error = assert_delivery_error(:invalid_response) { @points.get("service-points") }
    assert_nil error.cause
    assert_not_includes error.full_message, @secret_key
  end

  test "response length streaming limit nesting and content type are bounded" do
    [ Response.new("{}", headers: { "content-length" => (Delivery::HttpJson::MAX_BYTES + 1).to_s }),
      Response.new("x" * (Delivery::HttpJson::MAX_BYTES + 1)) ].each do |response|
      @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points" ]] = ->(*) { response }
      assert_delivery_error(:response_too_large) { @points.get("service-points") }
    end
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points" ]] = ->(*) { Response.new("{}", headers: { "content-type" => "text/html" }) }
    assert_delivery_error(:invalid_response) { @points.get("service-points") }
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/service-points" ]] = ->(*) { Response.new("[" * 50 + "0" + "]" * 50) }
    assert_delivery_error(:invalid_response) { @points.get("service-points") }
  end

  test "external SQL transaction prevents all HTTP calls including checks" do
    Order.transaction do
      assert_delivery_error(:sql_transaction) { @points.get("service-points") }
      assert_delivery_error(:sql_transaction) { @points.post("service-points/000042/check-availability") }
      assert_delivery_error(:sql_transaction) { @shipping.get("contracts") }
    end
    assert_empty @requests
  end

  test "contract lookup permits only the exact read endpoint and keeps transport safeguards" do
    %w[contracts/ contracts/123 contracts/0 contracts/-1 contracts/123/ contracts/123?x=1 contracts/../123 contracts/123/validate].each do |path|
      assert_delivery_error(:invalid_request) { @shipping.get(path) }
    end
    %w[contracts contracts/123].each do |path|
      assert_delivery_error(:invalid_request) { @shipping.post(path) }
    end
    assert_empty @requests
    assert_equal [ @contract ], @shipping.get("contracts").fetch("data")
    assert_equal @configuration.authorization, @requests.sole["Authorization"]
    assert_equal OpenSSL::SSL::VERIFY_PEER, @connections.sole.verify_mode
    assert_equal [ 3, 5, 3, 0 ], @connections.map { |http| [ http.open_timeout, http.read_timeout, http.write_timeout, http.max_retries ] }.sole
  end

  test "list GET exposes Link without changing JSON return values or exposing other headers" do
    link = '<https://panel.sendcloud.sc/api/v3/contracts/?cursor=cD0xMjM%3D>; rel="next"'
    @handlers[[ "GET", "panel.sendcloud.sc", "/api/v3/contracts" ]] = ->(*) { Response.new("data" => [ @contract ], headers: { "link" => link, "set-cookie" => @secret_key }) }
    seen = []
    response = @shipping.get("contracts", page_size: 100) { |header| seen << header }
    assert_equal({ "data" => [ @contract ] }, response)
    assert_equal [ link ], seen
    assert_not_includes seen.to_json, @secret_key
  end

  test "environment credentials take precedence and are redacted on inspection" do
    # Stub reads, never print or write credential values.
    original = ENV.method(:[])
    env = ->(key) { { "SENDCLOUD_PUBLIC_KEY" => @public_key, "SENDCLOUD_SECRET_KEY" => @secret_key }[key] || original.call(key) }
    ENV.stub(:[], env) do
      loaded = Delivery::SendcloudConfiguration.load
      assert loaded.configured?
      assert_equal @configuration.authorization, loaded.authorization
      assert_not_includes loaded.inspect, @secret_key
    end
  end
end
