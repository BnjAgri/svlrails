require "test_helper"

class MetropolitanDeliveryRevisionTest < ActiveSupport::TestCase
  setup do
    @draft = YAML.safe_load_file(Rails.root.join("config/commercial_policy_21l_draft.yml"), aliases: false)
    @policy = CommercialPolicy.new(@draft)
  end

  test "revision is explicit and does not replace the default 21J policy" do
    assert_equal "21L-v1-draft", @policy.version
    assert_equal "21J-v1", @draft.fetch("supersedes")
    assert_equal "22E1-v2-draft", CommercialPolicy.load.version
    assert_equal "draft", @draft.fetch("publication_state")
    assert_equal false, @policy.checkout_enabled?
    assert_raises(CommercialPolicy::CheckoutDisabled) { @policy.assert_checkout_enabled! }
  end

  test "one customer zone includes both technical territories with a single shared price table" do
    zone = @draft.fetch("customer_delivery_zone")
    assert_equal "metropolitan_france", zone.fetch("code")
    assert_equal "France métropolitaine", zone.fetch("label")
    assert_equal %w[continental_france corsica], zone.fetch("technical_zones")
    assert_equal 390, @draft.dig("delivery", "relay", "customer_price_cents")
    assert_equal 890, @draft.dig("delivery", "home", "customer_price_cents")
    assert_equal %w[home relay], @draft.fetch("delivery").keys.sort
    @draft.dig("geography", "zones").each_value do |technical_zone|
      assert_equal %w[conditions_validation_state department_codes enabled_for_preview], technical_zone.keys.sort
    end
  end

  test "technical classification distinguishes Corsica without creating a second customer zone" do
    assert_equal "continental_france", @policy.zone_for(country_code: "FR", department_code: "84")
    assert_equal "corsica", @policy.zone_for(country_code: "FR", department_code: "2A")
    assert_equal "corsica", @policy.zone_for(country_code: "FR", department_code: "2B")
    assert_nil @policy.zone_for(country_code: "FR", department_code: "971")
    assert_nil @policy.zone_for(country_code: "BE", department_code: "84")
    assert_nil @policy.zone_for(country_code: "FR")
  end

  test "Corsica remains disabled with fiscal contract and availability validations pending" do
    assert_equal false, @draft.dig("geography", "zones", "corsica", "enabled_for_preview")
    assert_equal "pending_validation", @draft.dig("fiscal", "corsica")
    assert_equal "pending_validation", @draft.dig("carrier_contract", "corsica_service_conditions")
    assert_equal "pending_validation", @draft.dig("service_availability", "validation_state")
    %w[2A 2B].each do |department|
      %w[relay home].each do |mode|
        assert_raises(CommercialPolicy::DestinationNotAllowed) { preview(@policy, department, mode, 7900) }
      end
    end
  end

  test "a hypothetical validated simulation uses exactly the same prices for both territories" do
    # Only an in-memory test copy; no validation or activation of the actual draft.
    copy = @draft.deep_dup
    copy["fiscal"]["corsica"] = "validated"
    copy["carrier_contract"]["corsica_service_conditions"] = "validated"
    copy["geography"]["zones"]["corsica"].merge!("enabled_for_preview" => true, "conditions_validation_state" => "validated")
    simulated = CommercialPolicy.new(copy)
    [ [ "relay", 0, 390 ], [ "relay", 5999, 390 ], [ "relay", 6000, 0 ], [ "relay", 6001, 0 ],
      [ "home", 0, 890 ], [ "home", 5999, 890 ], [ "home", 6000, 890 ], [ "home", 17500, 890 ] ].each do |mode, net, expected|
      %w[84 2A 2B].each { |department| assert_equal expected, preview(simulated, department, mode, net) }
    end
    assert_raises(CommercialPolicy::CheckoutDisabled) { simulated.assert_checkout_enabled! }
    assert_equal false, @draft.dig("geography", "zones", "corsica", "enabled_for_preview")
  end

  test "revision requires availability to match each verified destination" do
    # The draft declares the requirement; live address/service verification is
    # still to be implemented, and no successful selection is fabricated here.
    validation = @draft.fetch("service_availability")
    assert_equal true, validation.fetch("required_for_each_selection")
    assert_equal true, validation.fetch("must_match_verified_destination")
    assert_equal "refuse_and_request_another_selection", validation.fetch("unavailable_selection")
  end

  test "publication or checkout activation is rejected even for the proposed revision" do
    [ { "publication_state" => "published" }, { "commercial_checkout_enabled" => true } ].each do |change|
      assert_raises(CommercialPolicy::InvalidConfiguration) { CommercialPolicy.new(@draft.merge(change)) }
    end
  end

  private

  def preview(policy, department, mode, net)
    policy.preview_shipping_cents(mode: mode, products_after_discount_cents: net, country_code: "FR", department_code: department)
  end
end
