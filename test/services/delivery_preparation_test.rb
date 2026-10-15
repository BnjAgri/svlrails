require "test_helper"
require_relative "../support/delivery_fakes"

class DeliveryPreparationTest < ActiveSupport::TestCase
  setup do
    @resolver = DeliveryFakes::Resolver.new
    @relay = DeliveryFakes::Provider.new
    @home = DeliveryFakes::Provider.new(kind: "home")
    @service = DeliveryFakes.preparation(resolver: @resolver, relay: @relay, home: @home)
    @request = Delivery::Request.new(DeliveryFakes.attributes)
    @owner = "a" * 64
  end

  test "default wiring never fabricates addresses or carrier availability" do
    error = assert_raises(Delivery::Preparation::Error) { Delivery::Preparation.build.search(@request, owner: @owner) }
    assert_equal :not_configured, error.code
    assert_equal "21J-v1", CommercialPolicy.load.version
    assert_equal false, @service.policy.checkout_enabled?
  end

  test "selection rereads canonical provider details and returns a frozen preview snapshot" do
    listing = @service.search(@request, owner: @owner)
    assert listing.fetch("test_data")
    token = listing.fetch("choices").sole.fetch("selection_token")
    snapshot = @service.select(@request, token: token, owner: @owner)
    assert_equal 2, @resolver.calls.size
    assert_equal [ { country_code: "FR", reference: "000042" } ], @relay.verifications
    assert_equal "000042", snapshot.dig("service", "reference")
    assert_equal "2 place Fictive", snapshot.dig("service", "street")
    assert_equal "1 rue Fictive", snapshot.dig("search_address", "street")
    assert_equal "metropolitan_france", snapshot.fetch("customer_zone")
    assert_equal "continental_france", snapshot.fetch("technical_zone")
    assert_equal false, snapshot.fetch("commercial_checkout_enabled")
    assert snapshot.fetch("test_data")
    assert_raises(FrozenError) { snapshot["service"]["name"].replace("Forged") }
  end

  test "home uses the same validation pipeline and retains its canonical address" do
    request = Delivery::Request.new(DeliveryFakes.attributes.merge(mode: "home"))
    listing = @service.search(request, owner: @owner)
    result = @service.select(request, token: listing.fetch("choices").sole.fetch("selection_token"), owner: @owner)
    assert_empty @relay.searches
    assert_equal 2, @home.verifications.size
    assert_equal "home", result.fetch("mode")
    assert_equal result.dig("search_address", "street"), result.dig("service", "street")
    @home.overrides = { "street" => "A different address" }
    assert_error(:service_unavailable) { @service.search(request, owner: @owner) }
  end

  test "changed request owner mode or tampered token is refused before provider access" do
    token = @service.search(@request, owner: @owner).fetch("choices").sole.fetch("selection_token")
    [ DeliveryFakes.attributes.merge(street: "Changed"), DeliveryFakes.attributes.merge(mode: "home"),
      DeliveryFakes.attributes.merge(phone: "0611111111") ].each do |attributes|
      assert_error(:stale_selection) { @service.select(Delivery::Request.new(attributes), token: token, owner: @owner) }
    end
    assert_error(:stale_selection) { @service.select(@request, token: token, owner: "b" * 64) }
    [ nil, "forged", token + "x", [ token ], "x" * 9000 ].each do |invalid|
      assert_error(:stale_selection) { @service.select(@request, token: invalid, owner: @owner) }
    end
    assert_empty @relay.verifications
    assert_equal 1, @resolver.calls.size
  end

  test "an expired search is not an availability guarantee" do
    travel_to Time.zone.parse("2026-10-15 12:00:00") do
      token = @service.search(@request, owner: @owner).fetch("choices").sole.fetch("selection_token")
      travel 11.minutes
      assert_error(:stale_selection) { @service.select(@request, token: token, owner: @owner) }
    end
    assert_empty @relay.verifications
  end

  test "resolved or selected address changes require another search" do
    token = @service.search(@request, owner: @owner).fetch("choices").sole.fetch("selection_token")
    @resolver.overrides = { "reference" => "changed-canonical-address" }
    assert_error(:stale_selection) { @service.select(@request, token: token, owner: @owner) }
    @resolver.overrides = {}
    @relay.overrides = { "name" => "Changed relay name" }
    assert_error(:stale_selection) { @service.select(@request, token: token, owner: @owner) }
    @relay.overrides = { "reference" => "000043" }
    assert_error(:stale_selection) { @service.select(@request, token: token, owner: @owner) }
  end

  test "closed wrong country unconfirmed contract or wrong service is refused on reread" do
    token = @service.search(@request, owner: @owner).fetch("choices").sole.fetch("selection_token")
    [ { "available" => false }, { "country_code" => "BE" }, { "kind" => "home" },
      { "contract_validated" => false }, { "destination_reference" => "different-destination" } ].each do |override|
      @relay.overrides = override
      assert_error(:service_unavailable) { @service.select(@request, token: token, owner: @owner) }
    end
  end

  test "verified geography refuses Corsica overseas and foreign destinations and relay addresses" do
    [ { "department_code" => "2A" }, { "department_code" => "2B" },
      { "department_code" => "971" }, { "country_code" => "BE" } ].each do |override|
      @resolver.overrides = override
      assert_error(:destination_not_allowed) { @service.search(@request, owner: @owner) }
    end
    @resolver.overrides = {}
    @relay.overrides = { "department_code" => "2A", "postcode" => "20000" }
    assert_error(:destination_not_allowed) { @service.search(@request, owner: @owner) }
  end

  test "postal format alone never verifies an address and ambiguous or simulated proofs fail closed" do
    [ { "verified" => false }, { "department_code" => nil }, { "source" => "" }, { "simulated" => false } ].each do |override|
      @resolver.overrides = override
      assert_raises(Delivery::Preparation::Error) { @service.search(@request, owner: @owner) }
    end
    live = Delivery::Preparation.new(address_resolver: DeliveryFakes::Resolver.new, relay_provider: @relay, home_provider: @home)
    assert_raises(Delivery::Preparation::Error) { live.search(@request, owner: @owner) }
  end

  test "Locker can be selected only with provider availability and verified contract" do
    @relay.kind = "locker"
    token = @service.search(@request, owner: @owner).fetch("choices").sole.fetch("selection_token")
    assert_equal "locker", @service.select(@request, token: token, owner: @owner).dig("service", "kind")
  end

  test "phone requirement comes from the provider contract and is never assumed" do
    @request.phone = ""
    @relay.overrides = { "phone_required" => true }
    assert_error(:invalid_recipient) { @service.search(@request, owner: @owner) }
    @request.phone = "0600000000"
    assert_equal 1, @service.search(@request, owner: @owner).fetch("choices").size
  end

  test "empty and timeout responses do not restore a previous choice" do
    @relay.empty = true
    assert_empty @service.search(@request, owner: @owner).fetch("choices")
    @relay.empty = false
    token = @service.search(@request, owner: @owner).fetch("choices").sole.fetch("selection_token")
    @relay.failure = Timeout::Error.new
    assert_raises(Delivery::Preparation::Error) { @service.search(@request, owner: @owner) }
    assert_raises(Delivery::Preparation::Error) { @service.select(@request, token: token, owner: @owner) }
  end

  test "invalid contact or country is refused without calling address providers" do
    [ { first_name: "" }, { street: "" }, { mode: "express" }, { country_code: "BE" }, { postcode: "abc" } ].each do |override|
      request = Delivery::Request.new(DeliveryFakes.attributes.merge(override))
      assert_error(:invalid_address) { @service.search(request, owner: @owner) }
    end
    assert_empty @resolver.calls
  end

  private

  def assert_error(code)
    error = assert_raises(Delivery::Preparation::Error) { yield }
    assert_equal code, error.code
  end
end
