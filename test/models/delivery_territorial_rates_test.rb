require "test_helper"
require_relative "../support/stripe_checkout_preparation_helpers"

class DeliveryTerritorialRatesTest < ActiveSupport::TestCase
  include StripeCheckoutPreparationHelpers

  test "owner rates apply to all four foods and accessory shipping without changing TTC" do
    [ [ "84", 550, 7488, 412 ], [ "20", 210, 7738, 162 ], [ "2A", 210, 7738, 162 ], [ "2B", 210, 7738, 162 ] ].each do |department, rate, ht, tax|
      quote = calculate_for(department)
      assert_equal [ 7900, ht, tax ], quote.data.fetch("totals").values_at("total_cents", "total_excl_tax_cents", "tax_cents")
      assert_equal rate, quote.data.dig("delivery", "tax_rate_bps")
      quote.data.fetch("fiscal").fetch("products").each_value { |rule| assert_equal rate, rule.fetch("rate_bps") }
      home = calculate_for(department, mode: "home")
      assert_equal 8490, home.data.dig("totals", "total_cents")
      assert_equal 590, home.data.dig("delivery", "net_cents")
      assert_equal rate, home.data.dig("delivery", "tax_rate_bps")
      assert_equal 8490, home.data.fetch("tax_breakdown").sum { |group| group.fetch("total_excl_tax_cents") + group.fetch("tax_cents") }
    end
  end

  test "59.99 60 and 60.01 after discount use the same shared prices for all destinations" do
    %w[84 2A 2B].each do |department|
      [ [ 1901, 5999, 350 ], [ 1900, 6000, 0 ], [ 1899, 6001, 0 ] ].each do |discount, net, shipping|
        quote = calculate_for(department, discount: discount)
        assert_equal [ net, shipping, net + shipping ], quote.data.fetch("totals").values_at("products_after_discount_cents", "shipping_cents", "total_cents")
        assert_equal 590, calculate_for(department, mode: "home", discount: discount).data.dig("totals", "shipping_cents")
      end
    end
  end

  test "unresolved overseas and foreign tax destinations are refused" do
    [ [ "FR", "97" ], [ "FR", "971" ], [ "FR", nil ], [ "BE", "2A" ] ].each do |country, department|
      assert_raises(CommercialPolicy::DestinationNotAllowed) { CommercialPolicy.load.fiscal_for(country_code: country, department_code: department) }
    end
    assert_raises(CommercialPolicy::CheckoutDisabled) { CommercialPolicy.load.assert_checkout_enabled! }
  end

  private

  def calculate_for(department, mode: "relay", discount: nil)
    policy = CommercialPolicy.load
    fiscal = policy.fiscal_for(country_code: "FR", department_code: department)
    fiscal.fetch("products").each_value { |rule| assert_equal(department == "84" ? 550 : 210, rule.fetch("rate_bps")) }
    CalculateCommercialCheckout.new(lines: [ { product_id: 1, sku: "SVL-PAIL-P250", name: "Pot historique",
      unit_price_cents: 3950, quantity: 2 } ], policy: policy,
      delivery: { mode: mode, country_code: "FR", department_code: department, relay_reference: mode == "relay" ? "000042" : nil },
      fiscal: fiscal, promotion: discount && fixed_promotion(discount), at: Time.current, payment_minimum_cents: 50).call
  end
end
