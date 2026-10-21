require "test_helper"
require "minitest/mock"

class PackagingSelectorTest < ActiveSupport::TestCase
  SOFT = "SVL-PAIL-S100"
  POT = "SVL-PAIL-P250"
  CARTON = "CARTON_M"

  test "soft quantities select E5 G7 and carton at every boundary without asserting capacity" do
    { 1 => "E/5", 3 => "E/5", 4 => "G/7", 6 => "G/7", 7 => CARTON, 100_000 => CARTON }.each do |quantity, id|
      result = provisional_selector.call(lines: [ line(SOFT, quantity) ])
      assert_equal id, result.fetch("packaging_id")
      assert_equal "provisional_profile", result.fetch("code")
      assert_blocked(result)
    end
  end

  test "one two and three pots including the same SKU Duo count units" do
    { 1 => "E/5", 2 => "E/5", 3 => CARTON }.each do |quantity, id|
      result = provisional_selector.call(lines: [ line(POT, quantity) ])
      assert_equal id, result.fetch("packaging_id")
      assert_equal 289 * quantity, result.fetch("contents_weight_grams")
      assert_nil result.fetch("parcel_weight_grams")
      assert_blocked(result)
    end
  end

  test "all three flexible references aggregate independently of line order" do
    lines = [ line(SOFT, 1), line("SVL-COMP-100", 1), line("SVL-SPIRATHLON-110", 2) ]
    selector = provisional_selector
    result = selector.call(lines: lines)
    assert_equal "G/7", result.fetch("packaging_id")
    assert_equal 440, result.fetch("contents_weight_grams")
    assert_equal result, selector.call(lines: lines.reverse)
    assert_not lines.frozen?
    assert_not lines.first.frozen?
  end

  test "any mix of pots and flexible products provisionally chooses carton" do
    [ 1, 3, 7 ].each do |quantity|
      result = provisional_selector.call(lines: [ line(POT, 1), line(SOFT, quantity) ])
      assert_equal CARTON, result.fetch("packaging_id")
      assert_blocked(result)
    end
  end

  test "empty unknown and malformed baskets are refused including fictitious soft 250g" do
    selector = provisional_selector
    assert_equal "empty_cart", selector.call(lines: []).fetch("code")
    [ "UNKNOWN", "SVL-PAIL-S250" ].each do |sku|
      result = selector.call(lines: [ line(sku, 1) ])
      assert_equal "unknown_product", result.fetch("code")
      assert_nil result.fetch("packaging_id")
      assert_blocked(result)
    end
    [ nil, {}, [ nil ], [ line(SOFT, 0) ], [ line(SOFT, -1) ], [ line(SOFT, "2") ],
      [ line(SOFT, 2_147_483_648) ], [ line(SOFT, 1), line(SOFT, 2) ] ].each do |lines|
      result = selector.call(lines: lines)
      assert_equal "invalid_lines", result.fetch("code")
      assert_blocked(result)
    end
  end

  test "missing net or shipping weights and inconsistent data never fall back to net weight" do
    [ nil, 0, -1, 99, "110", 110.0 ].each do |weight|
      result = provisional_selector.call(lines: [ line(SOFT, 1).merge("shipping_weight_grams" => weight) ])
      assert_equal "invalid_product_weight", result.fetch("code")
      assert_nil result.fetch("contents_weight_grams")
      assert_blocked(result)
    end
    [ nil, 0, 250, 100.0 ].each do |net|
      result = provisional_selector.call(lines: [ line(SOFT, 1).merge("net_weight_grams" => net) ])
      assert_equal "invalid_product_weight", result.fetch("code")
    end
    result = provisional_selector.call(lines: [ line(POT, 2).merge("shipping_weight_grams" => 250) ])
    assert_equal "invalid_product_weight", result.fetch("code")
  end

  test "server measurements and exact capacity trial produce physical readiness only" do
    lines = [ line(POT, 2) ]
    profiles = { "E/5" => measured_profile(lines) }
    selector = Delivery::PackagingSelector.new(profiles: profiles)
    profiles["E/5"]["packaging_weight_grams"] = 999
    result = selector.call(lines: lines)
    assert_equal "physically_ready", result.fetch("code")
    assert_equal 578, result.fetch("contents_weight_grams")
    assert_equal 42, result.fetch("packaging_weight_grams")
    assert_equal 620, result.fetch("parcel_weight_grams")
    assert_equal "SYNTHETIC-FIT", result.fetch("capacity_reference")
    assert result.fetch("physical_capacity_validated")
    assert_not result.fetch("manual_preparation_required")
    assert_not result.fetch("shipping_authorized")
    assert_equal "unchecked", result.fetch("carrier_eligibility")
    assert_equal "unchecked", result.fetch("relay_availability")
    assert_not result.fetch("commercial_checkout_enabled")
    assert_raises(FrozenError) { result.fetch("profile").fetch("exterior_dimensions_mm") << 1 }
  end

  test "validated measurements without capacity never authorize an automatic parcel" do
    lines = [ line(SOFT, 7) ]
    profile = measured_profile(lines).merge("capacity_checks" => [])
    result = select_profile(CARTON, profile, lines)
    assert_equal "capacity_unvalidated", result.fetch("code")
    assert_blocked(result)
    # No extrapolation to larger, smaller, other SKU or different unit weights.
    profile = measured_profile(lines)
    [ [ line(SOFT, 8) ], [ line(SOFT, 9_999) ], [ line("SVL-COMP-100", 7) ],
      [ line(SOFT, 7).merge("shipping_weight_grams" => 111) ] ].each do |basket|
      result = select_profile(CARTON, profile, basket)
      assert_equal "capacity_unvalidated", result.fetch("code")
      assert_blocked(result)
    end
  end

  test "a failed physical fit requires manual preparation without choosing another parcel" do
    lines = [ line(SOFT, 7) ]
    profile = measured_profile(lines)
    profile.fetch("capacity_checks").sole["fits"] = false
    result = select_profile(CARTON, profile, lines)
    assert_equal "capacity_exceeded", result.fetch("code")
    assert_equal CARTON, result.fetch("packaging_id")
    assert_blocked(result)
  end

  test "incomplete provisional or ambiguous attestations fail closed" do
    lines = [ line(SOFT, 1) ]
    { "validation_state" => "provisional", "validation_reference" => " ",
      "exterior_dimensions_mm" => [ 230, 130, nil ], "packaging_weight_grams" => nil }.each do |key, value|
      assert_blocked(select_profile("E/5", measured_profile(lines).merge(key => value), lines))
    end
    [ { "validation_reference" => nil }, { "validation_state" => "provisional" }, { "fits" => "true" } ].each do |override|
      profile = measured_profile(lines)
      profile.fetch("capacity_checks").sole.merge!(override)
      assert_equal "capacity_unvalidated", select_profile("E/5", profile, lines).fetch("code")
    end
    profile = measured_profile(lines)
    profile.fetch("capacity_checks") << profile.fetch("capacity_checks").sole.deep_dup
    assert_equal "capacity_unvalidated", select_profile("E/5", profile, lines).fetch("code")
    assert_equal "missing_profile", select_profile("G/7", profile, lines).fetch("code")
  end

  test "a historical carton identifier cannot silently reuse the measured M carton" do
    selector = Delivery::PackagingSelector.new(profiles: { "CARTON_23_13_12" => measured_profile([ line(POT, 3) ]) })
    result = selector.call(lines: [ line(POT, 3) ])
    assert_equal "CARTON_M", result.fetch("packaging_id")
    assert_equal "missing_profile", result.fetch("code")
    assert_blocked(result)
  end

  test "preparatory registry interface cannot populate operational profiles or open checkout" do
    registry = Delivery::CartParcelProfiles.new
    lines = [ line(POT, 2) ]
    selector = Delivery::PackagingSelector.new(profiles: { "E/5" => measured_profile(lines) })
    assert registry.packaging_for_lines(lines, selector: selector).fetch("physical_capacity_validated")
    assert_blocked(registry.packaging_for_lines(lines))
    assert_raises(Delivery::Preparation::Error) { registry.for_lines!(lines) }
    [ "test", "development", "production" ].each do |environment|
      Rails.stub(:env, ActiveSupport::StringInquirer.new(environment)) do
        assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckoutAccess.public! }
      end
    end
  end

  private

  def provisional_selector
    profiles = %w[E/5 G/7 CARTON_M].to_h do |id|
      [ id, { "validation_state" => "provisional", "validation_reference" => nil,
        "exterior_dimensions_mm" => nil, "packaging_weight_grams" => nil, "capacity_checks" => [] } ]
    end
    Delivery::PackagingSelector.new(profiles: profiles)
  end

  def line(sku, quantity)
    net = { SOFT => 100, "SVL-COMP-100" => 100, "SVL-SPIRATHLON-110" => 110, POT => 250 }.fetch(sku, 100)
    { "sku" => sku, "quantity" => quantity, "net_weight_grams" => net,
      "shipping_weight_grams" => sku == POT ? 289 : net + 5 }
  end

  def measured_profile(lines)
    # Entirely synthetic dimensions and tare, never operational measurements.
    { "validation_state" => "validated", "validation_reference" => "SYNTHETIC-MEASUREMENTS",
      "exterior_dimensions_mm" => [ 300, 200, 100 ], "packaging_weight_grams" => 42,
      "capacity_checks" => [ {
        "contents" => lines.to_h { |item| [ item.fetch("sku"), item.fetch("quantity") ] },
        "unit_shipping_weights_grams" => lines.to_h { |item| [ item.fetch("sku"), item.fetch("shipping_weight_grams") ] },
        "validation_state" => "validated", "validation_reference" => "SYNTHETIC-FIT", "fits" => true
      } ] }
  end

  def select_profile(id, profile, lines)
    Delivery::PackagingSelector.new(profiles: { id => profile }).call(lines: lines)
  end

  def assert_blocked(result)
    assert_not result.fetch("physical_capacity_validated")
    assert result.fetch("manual_preparation_required")
    assert_not result.fetch("shipping_authorized")
    assert_not result.fetch("commercial_checkout_enabled")
  end
end
