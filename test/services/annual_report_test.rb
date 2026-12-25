require "test_helper"
require_relative "../support/annual_report_data"

class AnnualReportTest < ActiveSupport::TestCase
  include AnnualReportData

  test "paid shipped and completed guest orders retain discounted historical amounts and free shipping" do
    orders = %i[paid sent done].each_with_index.map { |status, index| report_order(status: status, intent: "pi_#{index}", shipping: index * 100) }
    report = Admin::AnnualReport.new(year: 2026, source: report_source(orders.map { |order| movement(order) }))
    assert_equal({ orders: 3, ht: 3000, tax: 165, ttc: 3165, shipping: 300, refunds: 0, net: 3165 }, report.totals)
    assert_equal report.totals, report.totals(12)
    assert_empty report.warnings
    rows = CSV.parse(report.csv.delete_prefix("\uFEFF"), headers: true, col_sep: ";")
    assert_equal %w[0,00 1,00 2,00], rows.map { |row| row["port_facture_eur"] }
    assert_equal 3000, rows.sum { |row| (BigDecimal(row["montant_ht_eur"].tr(",", ".")) * 100).to_i }
  end

  test "Stripe movement dates determine Paris year regardless of webhook reception" do
    order = report_order(paid_at: Time.utc(2027, 1, 2))
    transactions = [ movement(order, date: Time.utc(2026, 12, 31, 22, 59, 59)) ]
    assert_equal 1, Admin::AnnualReport.new(year: 2026, source: report_source(transactions)).totals[:orders]
    transactions[0]["created"] = Time.utc(2026, 12, 31, 23).to_i
    assert_equal 0, Admin::AnnualReport.new(year: 2026, source: report_source(transactions)).totals[:orders]
    report = Admin::AnnualReport.new(year: 2027, source: report_source(transactions))
    assert_equal 1, report.totals(1)[:orders]
    assert_equal "2027-01-01T00:00:00+01:00", report.operations.sole[:date].iso8601
  end

  test "partial full and interannual refunds are separate negative operations without duplicate counting" do
    order = report_order(total: 2110, tax: 110, shipping: 350)
    partial = movement(order, refund: 555, id: "re_partial")
    full_order = report_order(intent: "pi_full", paid_at: Time.utc(2025, 12, 20))
    full = movement(full_order, refund: 1055)
    report = Admin::AnnualReport.new(year: 2026, source: report_source([ movement(order), partial, partial, full ]))
    assert_equal 3, report.operations.size
    assert_equal 1610, report.totals[:refunds]
    assert_equal 500, report.totals[:net]
    partial_row = report.operations.find { |row| row[:refund] == "re_partial" }
    assert_nil partial_row[:ht]
    assert_nil partial_row[:shipping]
    full_row = report.operations.find { |row| row[:refund] == full["source"]["id"] }
    assert_equal [ -1000, -55 ], full_row.values_at(:ht, :tax)
    rows = CSV.parse(report.csv.delete_prefix("\uFEFF"), headers: true, col_sep: ";")
    assert_equal 500, rows.sum { |row| (BigDecimal(row["montant_ttc_eur"].tr(",", ".")) * 100).to_i }
    assert_equal "-5,55", rows.find { |row| row["remboursement"] == "re_partial" }["montant_ttc_eur"]
  end

  test "unsuccessful refunds unmatched payments unpaid and test orders are excluded and reported" do
    order = report_order
    unpaid = report_order(status: :pending, intent: "pi_pending", paid_at: nil)
    transactions = [ movement(unpaid), movement(order, refund: 100, status: "pending"), movement(order, refund: 100, status: "failed", id: "re_failed") ]
    sandbox = movement(order)
    sandbox["source"]["livemode"] = false
    report = Admin::AnnualReport.new(year: 2026, source: report_source(transactions + [ sandbox ]))
    assert_equal 0, report.totals[:orders]
    assert_equal 0, report.totals[:refunds]
    assert report.warnings.any? { |warning| warning.include?("non rapprochée") }
    assert report.warnings.any? { |warning| warning.include?("pending") }
  end

  test "unknown historical tax is unavailable and zero activity is zero" do
    order = report_order(historical: false)
    report = Admin::AnnualReport.new(year: 2026, source: report_source([ movement(order) ]))
    assert_nil report.totals[:ht]
    assert_nil report.totals[:tax]
    assert_equal 1055, report.totals[:ttc]
    empty = Admin::AnnualReport.new(year: 2024, source: report_source([]))
    assert empty.totals.values.all?(&:zero?)
    assert_equal 1, CSV.parse(empty.csv.delete_prefix("\uFEFF"), col_sep: ";").size
  end

  test "historical rounding is summed from tax groups without applying today's rates" do
    groups = [
      { "net_cents" => 50, "total_excl_tax_cents" => 47, "tax_cents" => 3 },
      { "net_cents" => 51, "total_excl_tax_cents" => 48, "tax_cents" => 3 }
    ]
    order = report_order(total: 101, groups: groups)
    report = Admin::AnnualReport.new(year: 2026, source: report_source([ movement(order) ]))
    assert_equal [ 95, 6, 101 ], report.totals.values_at(:ht, :tax, :ttc)
  end

  test "Rails sandbox marker excludes even a live-looking synthetic movement" do
    order = report_order
    product = Product.create!(name: "Produit fictif", slug: "annual-sandbox", price_cents: 500)
    promotion = PromotionCode.create!(code: "ANNUALTEST", fixed_amount_cents: 100, active: true)
    StripeSandboxRun.create!(order: order, product: product, promotion_code: promotion,
      reference: "SVL-SANDBOX-#{'b' * 32}", account_id: "acct_fixture", key_fingerprint: "0" * 64,
      operator_confirmed_at: Time.current, provenance: "synthetic")
    report = Admin::AnnualReport.new(year: 2026, source: report_source([ movement(order) ]))
    assert_equal 0, report.totals[:orders]
    assert_empty report.warnings
  end

  test "CSV text protection preserves numeric negative amounts" do
    assert_equal "'  =1+1", Admin::CsvExport.text("  =1+1")
    assert_equal "-0,01", Admin::CsvExport.money(-1)
    assert_equal "-10,55", Admin::CsvExport.money(-1055)
    assert_nil Admin::CsvExport.money(nil)
  end

  test "unmatched WordPress movements are ignored before the Paris cutover" do
    unknown = Struct.new(:id, :stripe_payment_intent_id, :total_cents).new(1, "pi_wordpress", 1055)
    before_cutover = Time.utc(2026, 12, 11, 22, 59, 59)
    old_charge = movement(unknown, date: before_cutover, id: "ch_wordpress")
    old_refund = movement(unknown, date: before_cutover, refund: 100, status: "failed", id: "re_wordpress")
    new_charge = movement(unknown, date: before_cutover + 1.second, id: "ch_after_cutover")
    order = report_order(paid_at: Time.utc(2025, 12, 20))
    rails_refund = movement(order, date: before_cutover, refund: 1055)

    report = Admin::AnnualReport.new(year: 2026, source: report_source([ old_charge, old_refund, new_charge, rails_refund ]))
    assert_equal 1055, report.totals[:refunds]
    assert_includes report.warnings.sole, "ch_after_cutover"
  end

  test "exceptional Stripe movements and failed refunds alert without changing financial totals" do
    order = report_order
    payment_reversal = movement(order, id: "ch_reversed").merge("type" => "payment_reversal")
    dispute = movement(order, id: "du_disputed").merge("type" => "adjustment", "reporting_category" => "dispute")
    refund_failure = movement(order, id: "re_failure", refund: 100, status: "failed")
    standalone_failure = movement(order, id: "re_standalone", refund: 100, status: "failed")
      .merge("type" => "refund_status", "alert" => "Remboursement échoué ou annulé (failed)")

    report = Admin::AnnualReport.new(year: 2026, source: report_source([
      movement(order), payment_reversal, dispute, refund_failure, standalone_failure
    ]))
    assert_equal [ 1, 0, 1055 ], report.totals.values_at(:orders, :refunds, :net)
    assert_equal 4, report.warnings.size
    %w[ch_reversed du_disputed re_failure re_standalone].each do |reference|
      assert_includes report.csv, reference
    end
  end

  test "Stripe failure never becomes an empty complete report" do
    source = ->(_) { raise Admin::StripeReportTransactions::Unavailable }
    report = Admin::AnnualReport.new(year: 2026, source: source)
    refute report.available?
    assert report.totals.values.all?(&:nil?)
    assert_empty report.operations
  end
end
