require "test_helper"
require "minitest/mock"

class StripeReportTransactionsTest < ActiveSupport::TestCase
  Page = Struct.new(:rows) do
    def auto_paging_each(&block)
      rows.each(&block)
    end
  end

  test "official list services paginate financial operations and flag pending refunds" do
    period = Admin::AnnualReport::ZONE.local(2026)...Admin::AnnualReport::ZONE.local(2027)
    charge = Stripe::StripeObject.construct_from(id: "ch_example", object: "charge", payment_intent: "pi_example",
      paid: true, captured: true, currency: "eur", livemode: true, billing_details: { name: "Synthetic private field" })
    transaction = Stripe::StripeObject.construct_from(id: "txn_example", type: "charge", created: period.begin.to_i, amount: 1055, currency: "eur", source: "ch_example")
    payout = Stripe::StripeObject.construct_from(id: "txn_payout", type: "payout", source: "po_example")
    refund = Stripe::StripeObject.construct_from(id: "re_pending", status: "pending", balance_transaction: nil, created: period.begin.to_i, payment_intent: "pi_example")
    balances = Minitest::Mock.new
    refunds = Minitest::Mock.new
    charges = Minitest::Mock.new
    charges.expect(:retrieve, charge) { |id, params, _options| id == "ch_example" && params.empty? }
    balances.expect(:list, Page.new([ transaction, payout ])) do |params, options|
      assert_equal({ gte: period.begin.to_i, lt: period.end.to_i }, params[:created])
      refute params.key?(:expand)
      assert_equal 100, params[:limit]
      assert options[:stripe_version].present?
      true
    end
    refunds.expect(:list, Page.new([ refund ])) do |params, _options|
      assert_equal({ lt: period.end.to_i }, params[:created])
      true
    end
    v1 = Struct.new(:balance_transactions, :refunds, :charges).new(balances, refunds, charges)
    client = Struct.new(:v1).new(v1)
    source = Admin::StripeReportTransactions.new(client: client)
    result = source.call(period)
    assert_equal %w[charge refund_status], result.pluck("type")
    refute result.first["source"].key?("billing_details")
    assert_equal "re_pending", result.last.dig("source", "id")
    balances.verify
    refunds.verify
    charges.verify
  end

  test "individual refund and dispute sources use their corresponding read endpoints" do
    period = Time.utc(2026)...Time.utc(2027)
    refund = Stripe::StripeObject.construct_from(id: "re_example", object: "refund")
    dispute = Stripe::StripeObject.construct_from(id: "dp_example", object: "dispute")
    movements = [
      Stripe::StripeObject.construct_from(id: "txn_refund", type: "refund", source: "re_example"),
      Stripe::StripeObject.construct_from(id: "txn_dispute", type: "adjustment", source: "dp_example")
    ]
    balances = Minitest::Mock.new
    refunds = Minitest::Mock.new
    disputes = Minitest::Mock.new
    balances.expect(:list, Page.new(movements)) { |params, _options| !params.key?(:expand) }
    refunds.expect(:retrieve, refund) { |id, params, _options| id == "re_example" && params.empty? }
    refunds.expect(:list, Page.new([])) { |_, _| true }
    disputes.expect(:retrieve, dispute) { |id, params, _options| id == "dp_example" && params.empty? }
    client = Struct.new(:v1).new(Struct.new(:balance_transactions, :refunds, :disputes).new(balances, refunds, disputes))

    rows = Admin::StripeReportTransactions.new(client: client).call(period)
    assert_equal %w[refund dispute], rows.map { |row| row.dig("source", "object") }
    [ balances, refunds, disputes ].each(&:verify)
  end

  test "only a dedicated restricted live key can initialize the Stripe client" do
    period = Time.utc(2026)...Time.utc(2027)
    balances = Struct.new(:page) { def list(*) = page }.new(Page.new([]))
    client = Struct.new(:v1).new(Struct.new(:balance_transactions, :refunds).new(balances, balances))
    environment = ActiveSupport::StringInquirer.new("production")
    Rails.stub(:env, environment) do
      [ nil, "sk_live_Fake", "rk_test_Fake" ].each do |key|
        keys = { "STRIPE_REPORT_SECRET_KEY" => key, "STRIPE_SECRET_KEY" => "rk_live_Checkout" }
        ENV.stub(:[], ->(name) { keys[name] }) do
          Stripe::StripeClient.stub(:new, ->(*) { flunk "Unexpected Stripe client" }) do
            assert_raises(Admin::StripeReportTransactions::Unavailable) { Admin::StripeReportTransactions.new.call(period) }
          end
        end
      end
      ENV.stub(:[], ->(name) { "rk_live_Report" if name == "STRIPE_REPORT_SECRET_KEY" }) do
        factory = lambda do |key|
          assert_equal "rk_live_Report", key
          client
        end
        Stripe::StripeClient.stub(:new, factory) do
          assert_empty Admin::StripeReportTransactions.new.call(period)
        end
      end
    end
  end

  test "permission errors discard the whole reading" do
    balances = Object.new
    def balances.list(*)
      raise Stripe::PermissionError, "synthetic permission denial"
    end
    client = Struct.new(:v1).new(Struct.new(:balance_transactions).new(balances))
    source = Admin::StripeReportTransactions.new(client: client)
    period = Time.utc(2026)...Time.utc(2027)
    assert_raises(Admin::StripeReportTransactions::Unavailable) { source.call(period) }
  end
end
