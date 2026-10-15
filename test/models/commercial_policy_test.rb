require "test_helper"

class CommercialPolicyTest < ActiveSupport::TestCase
  setup do
    @policy = CommercialPolicy.load
  end

  test "relay threshold is inclusive and applies to products after discount" do
    assert_equal 390, preview("relay", 5999)
    assert_equal 0, preview("relay", 6000)
    assert_equal 0, preview("relay", 6001)
  end

  test "home always costs 890 even for large or fully discounted baskets" do
    [ 0, 1750, 5999, 6000, 6001, 17500, 2_147_483_647 ].each do |subtotal|
      assert_equal 890, preview("home", subtotal)
    end
  end

  test "a one cent discount below the threshold restores paid relay delivery" do
    # Two 100 g sachets and one Spirathlon: 6000 TTC before a hypothetical code.
    before_discount = 2 * 1750 + 2500
    assert_equal 0, preview("relay", before_discount)
    assert_equal 390, preview("relay", before_discount - 1)
    assert_equal 6389, before_discount - 1 + preview("relay", before_discount - 1)
    assert_equal "products_before_discount", @policy.configuration.dig("promotions", "minimum_basis")
    assert_equal false, @policy.configuration.dig("promotions", "apply_to_shipping")
  end

  test "all 94 continental departments are explicit and classified" do
    expected = ((1..19).to_a + (21..95).to_a).map { |number| format("%02d", number) }
    assert_equal expected, @policy.configuration.dig("geography", "zones", "continental_france", "department_codes")
    expected.each do |department|
      assert_equal "continental_france", @policy.zone_for(country_code: "FR", department_code: department)
    end
  end

  test "foreign overseas unknown and unresolved destinations are refused for both modes" do
    [ [ "BE", "84" ], [ "FR", "971" ], [ "FR", "974" ], [ "FR", "976" ],
      [ "FR", "987" ], [ "FR", "988" ], [ "FR", "20" ], [ "FR", "96" ], [ "FR", nil ] ].each do |country, department|
      %w[relay home].each do |mode|
        assert_raises(CommercialPolicy::DestinationNotAllowed) do
          preview(mode, 7900, country_code: country, department_code: department)
        end
      end
    end
    assert_nil @policy.zone_for(country_code: "FR")
  end

  test "Corsica stays excluded even when only its preview flag is enabled" do
    [ "2A", "2B" ].each do |department|
      %w[relay home].each do |mode|
        assert_raises(CommercialPolicy::DestinationNotAllowed) { preview(mode, 7900, department_code: department) }
      end
    end
    config = @policy.configuration.deep_dup
    config["geography"]["zones"]["corsica"]["enabled_for_preview"] = true
    policy = CommercialPolicy.new(config)
    assert_raises(CommercialPolicy::DestinationNotAllowed) do
      policy.preview_shipping_cents(mode: "relay", products_after_discount_cents: 7900, country_code: "FR", department_code: "2A")
    end
  end

  test "Corsica can only enter a simulation after explicit conditions validation" do
    config = @policy.configuration.deep_dup
    config["geography"]["zones"]["corsica"].merge!("enabled_for_preview" => true, "conditions_validation_state" => "validated")
    policy = CommercialPolicy.new(config)
    assert_equal 890, policy.preview_shipping_cents(mode: "home", products_after_discount_cents: 7900, country_code: "FR", department_code: "2B")
    assert_raises(CommercialPolicy::CheckoutDisabled) { policy.assert_checkout_enabled! }
  end

  test "no provisional configuration can publish or enable the checkout" do
    assert_equal "21J-v1", @policy.version
    assert_equal false, @policy.checkout_enabled?
    assert_raises(CommercialPolicy::CheckoutDisabled) { @policy.assert_checkout_enabled! }
    [ [ "publication_state", "published" ], [ "commercial_checkout_enabled", true ] ].each do |key, value|
      assert_raises(CommercialPolicy::InvalidConfiguration) do
        CommercialPolicy.new(@policy.configuration.deep_dup.merge(key => value))
      end
    end
  end

  test "fiscal hypotheses and contract information remain pending and separate" do
    fiscal = @policy.configuration.fetch("fiscal")
    catalogue = YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml"))
    assert_equal catalogue.map { |product| product.fetch("sku") }.sort, fiscal.fetch("products").keys.sort
    assert_equal "pending_validation", fiscal.fetch("validation_state")
    fiscal.fetch("products").each_value do |product|
      assert_equal 550, product.fetch("announced_rate_basis_points")
      assert_equal "pending_validation", product.fetch("validation_state")
    end
    assert_equal "pending_validation", fiscal.dig("shipping", "validation_state")
    assert_nil @policy.configuration.dig("carrier_contract", "indicative_costs")
    assert_nil @policy.configuration.dig("carrier_contract", "actual_parcel_weights")
  end

  test "configuration is immutable including nested data and detached from its caller" do
    config = @policy.configuration.deep_dup
    policy = CommercialPolicy.new(config)
    config["delivery"]["relay"]["customer_price_cents"] = 999
    assert_equal 390, policy.configuration.dig("delivery", "relay", "customer_price_cents")
    assert_raises(FrozenError) { policy.configuration["delivery"]["relay"]["customer_price_cents"] = 999 }
    assert_raises(FrozenError) { policy.configuration["geography"]["zones"]["corsica"]["department_codes"] << "84" }
  end

  test "malformed configuration fails closed" do
    [ "390", 3.90, -1, nil ].each do |invalid|
      config = @policy.configuration.deep_dup
      config["delivery"]["relay"]["customer_price_cents"] = invalid
      assert_raises(CommercialPolicy::InvalidConfiguration) { CommercialPolicy.new(config) }
    end
    assert_raises(CommercialPolicy::InvalidConfiguration) { CommercialPolicy.new({}) }
    config = @policy.configuration.deep_dup
    config["delivery"]["home"]["free_from_products_after_discount_cents"] = 6000
    assert_raises(CommercialPolicy::InvalidConfiguration) { CommercialPolicy.new(config) }
  end

  test "unknown modes and non integer or out of range subtotals are refused" do
    assert_raises(ArgumentError) { preview("express", 6000) }
    [ -1, "6000", 6000.0, nil, 2_147_483_648 ].each do |invalid|
      assert_raises(ArgumentError) { preview("relay", invalid) }
    end
  end

  private

  def preview(mode, subtotal, country_code: "FR", department_code: "84")
    @policy.preview_shipping_cents(mode: mode, products_after_discount_cents: subtotal,
      country_code: country_code, department_code: department_code)
  end
end
