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
    alternatives = [
      [ exact.merge("features" => exact["features"] * 2), :ambiguous_candidates ],
      [ exact.merge("features" => []), :no_reliable_candidate ],
      [ exact.merge("type" => "invalid"), :invalid_response ],
      [ geocoded("99 rue Autre"), :street_mismatch ]
    ]
    { score: [ 0.2, :no_reliable_candidate ], postcode: [ "wrong", :postcode_mismatch ], city: [ "wrong", :city_mismatch ],
      type: [ "street", :address_type ], context: [ ",", :department_mismatch ], citycode: [ "wrong", :department_mismatch ],
      id: [ nil, :missing_address_properties ] }.each do |field, (value, reason)|
      changed = exact.deep_dup
      changed["features"].first["properties"][field.to_s] = value
      alternatives << [ changed, reason ]
    end
    alternatives.each do |response, reason|
      @handlers[[ "GET", "data.geopf.fr", "/geocodage/search" ]] = ->(*) { Response.new(response) }
      error = assert_delivery_error(:invalid_address) { @resolver.resolve(address: @request.address_attributes) }
      assert_equal reason, error.reason
    end
  end

  test "Corsica uses IGN administrative evidence and continues to the same carrier checks" do
    @handlers[[ "GET", "data.geopf.fr", "/geocodage/search" ]] = lambda do |request|
      point_address = URI.decode_www_form(request.uri.query).to_h.fetch("q").start_with?("2 ")
      Response.new(geocoded(point_address ? "2 rue Fictive" : "1 rue Fictive", department: "2A"))
    end
    assert_equal 1, @preparation.search(@request, owner: @owner).fetch("choices").size
    assert @requests.any? { |request| request.uri.host == "panel.sendcloud.sc" }
  end

  test "a Corsican point retains its resolved department despite a continental search address" do
    @handlers[[ "GET", "data.geopf.fr", "/geocodage/search" ]] = lambda do |request|
      point_address = URI.decode_www_form(request.uri.query).to_h.fetch("q").start_with?("2 ")
      Response.new(geocoded(point_address ? "2 rue Fictive" : "1 rue Fictive", department: point_address ? "2B" : "84"))
    end
    choice = @preparation.search(@request, owner: @owner).fetch("choices").sole
    assert_equal "2B", choice.fetch("department_code")
  end
end
