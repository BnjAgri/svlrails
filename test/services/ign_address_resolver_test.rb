require "test_helper"
require_relative "../support/sendcloud_http_fakes"

class IgnAddressResolverTest < ActiveSupport::TestCase
  include SendcloudHttpFakes
  self.use_transactional_tests = false

  setup { configure_http_fakes }

  test "resolved administrative context comes from IGN and preserves canonical address" do
    proof = @resolver.resolve(address: @request.address_attributes)
    assert_equal "84", proof["department_code"]
    assert_equal "ign:84001_0001_1", proof["reference"]
    assert_equal "ign-geoplateforme", proof["source"]
    assert_equal true, proof["verified"]
    assert_equal false, proof["simulated"]
    assert_nil @requests.sole["Authorization"]
  end

  test "ambiguous weak partial different city and different street matches are refused" do
    exact = geocoded
    alternatives = [ exact.merge("features" => exact["features"] * 2), { "type" => "FeatureCollection", "features" => [] },
      geocoded("99 rue Autre") ]
    %w[score postcode city type context citycode].each do |field|
      changed = exact.deep_dup
      changed["features"].first["properties"][field] = field == "score" ? 0.2 : "wrong"
      alternatives << changed
    end
    alternatives.each do |response|
      @handlers[[ "GET", "data.geopf.fr", "/geocodage/search" ]] = ->(*) { Response.new(response) }
      assert_delivery_error(:invalid_address) { @resolver.resolve(address: @request.address_attributes) }
    end
  end

  test "Corsica is refused from resolved administrative evidence before Sendcloud is called" do
    @handlers[[ "GET", "data.geopf.fr", "/geocodage/search" ]] = ->(*) { Response.new(geocoded(department: "2A")) }
    assert_delivery_error(:destination_not_allowed) { @preparation.search(@request, owner: @owner) }
    assert @requests.all? { |request| request.uri.host == "data.geopf.fr" }
  end

  test "a Corsican point cannot bypass geography through a continental search address" do
    @handlers[[ "GET", "data.geopf.fr", "/geocodage/search" ]] = lambda do |request|
      point_address = URI.decode_www_form(request.uri.query).to_h.fetch("q").start_with?("2 ")
      Response.new(geocoded(point_address ? "2 rue Fictive" : "1 rue Fictive", department: point_address ? "2B" : "84"))
    end
    assert_empty @preparation.search(@request, owner: @owner).fetch("choices")
    assert_not @requests.any? { |request| request.method == "POST" }
  end
end
