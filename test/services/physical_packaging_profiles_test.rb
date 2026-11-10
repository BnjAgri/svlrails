require "test_helper"
require "minitest/mock"

class PhysicalPackagingProfilesTest < ActiveSupport::TestCase
  test "owner measurements preserve calculated and observed reference weights separately" do
    { "E/5" => [ 2, [ 240, 280, 50 ], 10, 610, 620 ],
      "CARTON_M" => [ 3, [ 280, 130, 150 ], 145, 1045, 1350 ] }.each do |id, values|
      quantity, dimensions, tare, estimate, observed = values
      result = select_lines([ line("SVL-PAIL-P250", quantity) ])
      assert_equal id, result.fetch("packaging_id")
      assert_equal dimensions, result.dig("profile", "exterior_dimensions_mm")
      assert_equal tare, result.fetch("packaging_weight_grams")
      assert_equal estimate, result.fetch("parcel_weight_grams")
      assert_equal observed, result.fetch("observed_reference_weight_grams")
      assert result.fetch("physical_capacity_validated")
      assert_not result.fetch("shipping_authorized")
      assert_not result.fetch("commercial_checkout_enabled")
    end
  end

  test "known flexible family supports four through six units without claiming their exact measured weight" do
    [ [ line("SVL-PAIL-S100", 4) ], [ line("SVL-COMP-100", 5) ],
      [ line("SVL-SPIRATHLON-110", 6) ],
      [ line("SVL-PAIL-S100", 2), line("SVL-COMP-100", 2), line("SVL-SPIRATHLON-110", 2) ] ].each do |lines|
      result = select_lines(lines)
      assert_equal "G/7", result.fetch("packaging_id")
      assert_equal [ 350, 260, 100 ], result.dig("profile", "exterior_dimensions_mm")
      assert_equal 20, result.fetch("packaging_weight_grams")
      assert_equal 700, result.dig("profile", "reference_trial", "observed_weight_grams")
      assert_nil result.fetch("observed_reference_weight_grams")
      assert result.fetch("physical_capacity_validated")
      assert_not result.fetch("shipping_authorized")
    end
  end

  test "the smaller pot basket is physically supported but its gross weight remains an estimate" do
    result = select_lines([ line("SVL-PAIL-P250", 1) ])
    assert_equal "E/5", result.fetch("packaging_id")
    assert_equal 310, result.fetch("parcel_weight_grams")
    assert result.fetch("physical_capacity_validated")
    assert_nil result.fetch("observed_reference_weight_grams")
  end

  test "untried soft E5 mixed and oversized carton compositions require manual preparation" do
    [ [ line("SVL-PAIL-S100", 1) ], [ line("SVL-PAIL-S100", 3) ],
      [ line("SVL-PAIL-S100", 7) ], [ line("SVL-PAIL-P250", 4) ],
      [ line("SVL-PAIL-P250", 100_000) ],
      [ line("SVL-PAIL-P250", 1), line("SVL-COMP-100", 1) ] ].each do |lines|
      result = select_lines(lines)
      assert_equal "capacity_unvalidated", result.fetch("code")
      assert result.fetch("manual_preparation_required")
      assert_not result.fetch("shipping_authorized")
      draft = Delivery::SendcloudParcelPreparation.new.call(selection: result)
      assert_nil draft.fetch("parcel")
      assert_operator draft.fetch("suggested_weight_grams"), :>, 0
      assert_equal draft.fetch("suggested_weight_grams"), draft.fetch("weight_grams")
    end
  end

  test "ten paillettes sachets fit carton M by owner confirmation with an estimated weight" do
    result = select_lines([ line("SVL-PAIL-S100", 10) ])
    assert_equal "CARTON_M", result.fetch("packaging_id")
    assert_equal 1245, result.fetch("parcel_weight_grams")
    assert_equal "physically_ready", result.fetch("code")
    assert result.fetch("physical_capacity_validated")
    assert_not result.fetch("manual_preparation_required")
    assert_nil result.fetch("observed_reference_weight_grams")
    draft = Delivery::SendcloudParcelPreparation.new.call(selection: result)
    assert_equal 1250, draft.fetch("weight_grams")
    assert_equal "1250", draft.dig("parcel", "weight", "value")
    assert_equal %w[28 13 15], draft.dig("parcel", "dimensions").values_at("length", "width", "height")
    assert_not draft.fetch("shipping_authorized")
    [ 11, 20 ].each do |quantity|
      result = select_lines([ line("SVL-PAIL-S100", quantity) ])
      assert_not result.fetch("physical_capacity_validated")
      assert result.fetch("manual_preparation_required")
    end
  end

  test "missing or changed product weights cannot borrow a family validation" do
    lines = [ line("SVL-PAIL-P250", 2).merge("shipping_weight_grams" => nil) ]
    result = select_lines(lines)
    assert_equal "invalid_product_weight", result.fetch("code")
    assert_nil result.fetch("parcel_weight_grams")
    assert_equal [ 240, 280, 50 ], result.dig("profile", "exterior_dimensions_mm")
    result = select_lines([ line("SVL-PAIL-P250", 2).merge("shipping_weight_grams" => 310) ])
    assert_equal "capacity_unvalidated", result.fetch("code")
    assert_nil result.fetch("observed_reference_weight_grams")
  end

  test "an explicit negative exact trial overrides the family validation" do
    lines = [ line("SVL-PAIL-P250", 2) ]
    profiles = YAML.safe_load_file(Rails.root.join("config/packaging_profiles.yml"), aliases: false)
    profiles.fetch("E/5")["capacity_checks"] = [ { "contents" => { "SVL-PAIL-P250" => 2 },
      "unit_shipping_weights_grams" => { "SVL-PAIL-P250" => 300 }, "fits" => false,
      "validation_state" => "validated", "validation_reference" => "NEGATIVE-TEST" } ]
    result = Delivery::PackagingSelector.new(profiles: profiles).call(lines: lines)
    assert_equal "capacity_exceeded", result.fetch("code")
    assert result.fetch("manual_preparation_required")
  end

  test "catalogue unit weights preserve commercial nets and satisfy Product validations" do
    expected = { "SVL-PAIL-S100" => [ 100, 110 ], "SVL-COMP-100" => [ 100, 110 ],
      "SVL-SPIRATHLON-110" => [ 110, 120 ], "SVL-PAIL-P250" => [ 250, 300 ] }
    catalogue.each do |entry|
      assert_equal expected.fetch(entry.fetch("sku")), entry.values_at("net_weight_grams", "shipping_weight_grams")
      product = Product.new(entry.except("ingredients"))
      assert product.valid?, product.errors.full_messages.join(", ")
    end
  end

  test "Sendcloud preparation converts mm to cm and uses the higher reference gross weight" do
    { 2 => [ "620", "24", "28", "5" ], 3 => [ "1350", "28", "13", "15" ] }.each do |quantity, expected|
      draft = Delivery::SendcloudParcelPreparation.new.call(selection: select_lines([ line("SVL-PAIL-P250", quantity) ]))
      parcel = draft.fetch("parcel")
      assert_equal expected, [ parcel.dig("weight", "value"), *parcel.fetch("dimensions").values_at("length", "width", "height") ]
      assert_equal "g", parcel.dig("weight", "unit")
      assert_equal "cm", parcel.dig("dimensions", "unit")
      configuration = Delivery::SendcloudConfiguration.new(
        weight_grams: parcel.dig("weight", "value"),
        **parcel.fetch("dimensions").except("unit").transform_keys { |key| "#{key}_cm".to_sym },
        shipping_option_code: "mondial_relay:synthetic", contract_mode: "sendcloud",
        sender_street: "1 rue Fictive", sender_postcode: "84000", sender_city: "Ville fictive",
        parcel_validation_reference: "SYNTHETIC-ADAPTER-NOT-CARRIER-ACCEPTANCE")
      assert configuration.parcel_configured?
      assert_equal parcel, configuration.parcel
      assert_nil draft.fetch("weight_band")
      assert_not draft.key?("weigh_before_label")
      assert_not draft.fetch("shipping_authorized")
    end
    selection = select_lines([ line("SVL-PAIL-P250", 2) ]).deep_dup
    selection["parcel_weight_grams"] = 630
    selection["profile"]["exterior_dimensions_mm"] = [ 241, 281, 51 ]
    draft = Delivery::SendcloudParcelPreparation.new.call(selection: selection)
    assert_equal 630, draft.fetch("suggested_weight_grams")
    assert_equal %w[25 29 6], draft.dig("parcel", "dimensions").values_at("length", "width", "height")
  end

  test "physical readiness cannot populate the operational registry or bypass the public guard" do
    lines = [ line("SVL-PAIL-P250", 2) ]
    registry = Delivery::CartParcelProfiles.new
    assert registry.packaging_for_lines(lines).fetch("physical_capacity_validated")
    assert_raises(Delivery::Preparation::Error) { registry.for_lines!(lines) }
    %w[test development production].each do |environment|
      Rails.stub(:env, ActiveSupport::StringInquirer.new(environment)) do
        assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckoutAccess.public! }
      end
    end
  end

  test "estimates round upward without reusing the carton discrepancy" do
    { 1 => 350, 2 => 620, 3 => 1350, 4 => 1350 }.each do |quantity, expected|
      draft = Delivery::SendcloudParcelPreparation.new.call(selection: select_lines([ line("SVL-PAIL-P250", quantity) ]))
      assert_equal expected, draft.fetch("suggested_weight_grams")
      assert_equal expected, draft.fetch("weight_grams")
      assert_not draft.key?("weigh_before_label")
    end
    draft = Delivery::SendcloudParcelPreparation.new.call(selection: select_lines([ line("SVL-SPIRATHLON-110", 6) ]))
    assert_equal 750, draft.fetch("suggested_weight_grams")
    assert_equal "rounded_estimate", draft.fetch("weight_basis")
  end

  test "future admin correction replaces only the draft weight and preserves the default proposal" do
    selection = select_lines([ line("SVL-PAIL-P250", 2) ])
    before = selection.deep_dup
    [ 610, "615", 650 ].each do |weight|
      draft = Delivery::SendcloudParcelPreparation.new.call(selection: selection, weight_grams: weight)
      assert_equal 620, draft.fetch("suggested_weight_grams")
      assert_equal weight.to_i, draft.fetch("weight_grams")
      assert_equal weight.to_s, draft.dig("parcel", "weight", "value")
      assert_equal "manual_correction", draft.fetch("weight_basis")
      assert_not draft.key?("weigh_before_label")
      assert_not draft.fetch("shipping_authorized")
    end
    assert_equal before, selection
    # A correction can be below the reference gross, without going below the
    # confirmed conditioned products plus tare. It need not be a multiple of 50.
    draft = Delivery::SendcloudParcelPreparation.new.call(
      selection: select_lines([ line("SVL-PAIL-P250", 3) ]), weight_grams: 1101)
    assert_equal 1350, draft.fetch("suggested_weight_grams")
    assert_equal "1101", draft.dig("parcel", "weight", "value")
  end

  test "invalid or implausibly low corrections are refused without silently reverting to the default" do
    selection = select_lines([ line("SVL-PAIL-P250", 2) ])
    [ "", " ", "abc", "615g", "615.0", " 615", "+615", "1e3", "0615", 0, -1,
      "0", "-1", 609, "609", 615.0, true, false, [], {}, 10_000_000, "10000000" ].each do |weight|
      error = assert_raises(Delivery::Preparation::Error) do
        Delivery::SendcloudParcelPreparation.new.call(selection: selection, weight_grams: weight)
      end
      assert_equal :invalid_parcel_weight, error.code
    end
    missing = select_lines([ line("SVL-PAIL-P250", 2).merge("shipping_weight_grams" => nil) ])
    assert_nil Delivery::SendcloudParcelPreparation.new.call(selection: missing).fetch("weight_grams")
    error = assert_raises(Delivery::Preparation::Error) do
      Delivery::SendcloudParcelPreparation.new.call(selection: missing, weight_grams: 620)
    end
    assert_equal :invalid_parcel_weight, error.code
  end

  test "correction recomputes the weight band but cannot validate an untried composition or enable shipping" do
    selection = select_lines([ line("SVL-PAIL-P250", 1), line("SVL-COMP-100", 1) ])
    bands = [ { "min_grams" => 0, "max_grams" => 600 }, { "min_grams" => 600, "max_grams" => 1000 } ]
    draft = Delivery::SendcloudParcelPreparation.new.call(selection: selection, weight_grams: "575",
      weight_bands: bands, bands_reference: "SYNTHETIC-ONLY")
    assert_equal 600, draft.fetch("suggested_weight_grams")
    assert_equal 575, draft.fetch("weight_grams")
    assert_equal bands.first, draft.fetch("weight_band")
    assert draft.fetch("near_weight_boundary")
    assert_nil draft.fetch("parcel")
    assert_not draft.fetch("shipping_authorized")
    assert_not draft.fetch("commercial_checkout_enabled")
    assert_not draft.key?("weigh_before_label")
  end

  test "weight bands are server supplied with inclusive minimum exclusive maximum and proximity warning" do
    # Synthetic tariff thresholds only; no claim about this account's rates.
    bands = [ { "min_grams" => 0, "max_grams" => 500 },
      { "min_grams" => 500, "max_grams" => 1000 }, { "min_grams" => 1000, "max_grams" => 2000 } ]
    [ 499, 500, 501, 999, 1000, 1001 ].each do |weight|
      selection = select_lines([ line("SVL-PAIL-P250", 2) ]).merge(
        "parcel_weight_grams" => weight, "observed_reference_weight_grams" => weight)
      draft = Delivery::SendcloudParcelPreparation.new.call(selection: selection, weight_bands: bands, bands_reference: "SYNTHETIC-BANDS")
      assert_equal bands.find { |band| band.fetch("min_grams") <= weight && weight < band.fetch("max_grams") }, draft.fetch("weight_band")
      assert draft.fetch("near_weight_boundary")
      assert_not draft.key?("weigh_before_label")
      assert_not draft.fetch("shipping_authorized")
    end
    draft = Delivery::SendcloudParcelPreparation.new.call(selection: select_lines([ line("SVL-PAIL-P250", 2) ]), weight_bands: bands)
    assert_nil draft.fetch("weight_band")
    assert_nil draft.fetch("bands_reference")
  end

  test "archived API intervals are acceptance bounds rather than tariff breakpoints" do
    archive = JSON.parse(Rails.root.join("docs/diagnostics/sendcloud_duo_pots_250g_2026-10-16.json").read)
    ranges = archive.fetch("result").fetch("shipping_options").map { |option| option.fetch("weight_range") }.uniq
    ranges.each do |range|
      bounds = %w[min max].map { |key| (BigDecimal(range.fetch(key).fetch("value")) * 1000).to_i }
      bands = [ { "min_grams" => bounds.first, "max_grams" => bounds.last } ]
      [ bounds.first - 1, bounds.first, bounds.last - 1, bounds.last ].each do |weight|
        selection = select_lines([ line("SVL-PAIL-P250", 2) ]).merge(
          "parcel_weight_grams" => weight, "observed_reference_weight_grams" => weight)
        draft = Delivery::SendcloudParcelPreparation.new.call(selection: selection, weight_bands: bands, bands_reference: "ARCHIVED-ACCEPTANCE-NOT-TARIFF")
        assert_equal weight.between?(bounds.first, bounds.last - 1), draft.fetch("weight_band").present?
        assert_not draft.fetch("shipping_authorized")
      end
    end
  end

  private

  def catalogue
    weights = YAML.safe_load_file(Rails.root.join("config/product_shipping_weights.yml"), aliases: false)
    YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml"), aliases: false).map do |entry|
      entry.merge(weights.fetch(entry.fetch("sku")))
    end
  end

  def line(sku, quantity)
    catalogue.find { |entry| entry.fetch("sku") == sku }.slice("sku", "net_weight_grams", "shipping_weight_grams").merge("quantity" => quantity)
  end

  def select_lines(lines)
    Delivery::PackagingSelector.load.call(lines: lines)
  end
end
