require "test_helper"

class CalculateCommercialCheckoutTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @policy = CommercialPolicy.load
    @delivery = { mode: "relay", country_code: "FR", department_code: "84", relay_reference: "000042" }
    @now = Time.iso8601("2026-10-15T12:00:00Z")
  end

  test "single product without discount extracts tax and adds only configured shipping" do
    result = calculate
    assert_equal [ 1750, 0, 350, 2100 ], result.data.fetch("totals").values_at("subtotal_cents", "discount_cents", "shipping_cents", "total_cents")
    assert_equal [ 1659, 91 ], result.data.fetch("lines").first.values_at("total_excl_tax_cents", "tax_cents")
    assert_nil result.data.fetch("promotion")
    assert_equal "B10B-v1", result.data.fetch("algorithm_version")
    assert_equal "22E1-v2-draft", result.data.dig("policy", "version")
    assert_invariants result
  end

  test "Duo is two pots at 3950 without a separate pack SKU" do
    result = calculate(lines: [ line(sku: "SVL-PAIL-P250", unit_price_cents: 3950, quantity: 2) ])
    assert_equal 7900, result.data.dig("totals", "total_cents")
    assert_equal 0, result.data.dig("totals", "shipping_cents")
    assert_equal 1, result.data.fetch("lines").size
    assert_equal "SVL-PAIL-P250", result.data.fetch("lines").first.fetch("sku")
    assert_invariants result
  end

  test "complete paillettes lots cost 150 euros with remaining sachets at the unit price" do
    { 1 => 1750, 3 => 5250, 5 => 8750, 8 => 14000, 9 => 15750, 10 => 15000, 11 => 16750, 14 => 22000, 19 => 30750,
      20 => 30000, 21 => 31750 }.each do |quantity, expected|
      quote = calculate(lines: [ line(quantity: quantity) ])
      assert_equal expected, quote.data.dig("totals", "products_after_discount_cents")
      assert_equal quantity * 1750 - expected, quote.data.dig("totals", "quantity_discount_cents")
      assert_nil quote.data.fetch("promotion")
      assert_invariants quote
    end
    quote = calculate(lines: [ line(quantity: 10) ])
    assert_equal [ 17500, 2500, 0, 15000 ], quote.data.fetch("totals").values_at("subtotal_cents", "discount_cents", "shipping_cents", "total_cents")
    assert_equal [ 14218, 782 ], quote.data.fetch("lines").sole.values_at("total_excl_tax_cents", "tax_cents")
    assert_equal 15590, calculate(lines: [ line(quantity: 10) ], delivery: @delivery.merge(mode: "home", relay_reference: nil)).data.dig("totals", "total_cents")
  end

  test "exactly four paillettes sachets cost 66 euros shipped in either mode" do
    home = @delivery.merge(mode: "home", relay_reference: nil)
    [ @delivery, home ].each do |delivery|
      quote = calculate(lines: [ line(quantity: 4) ], delivery: delivery)
      assert_equal [ 7000, 400, 6600, 0, 6600 ], quote.data.fetch("totals").values_at(
        "subtotal_cents", "quantity_discount_cents", "products_after_discount_cents", "shipping_cents", "total_cents")
      assert_equal [ 6256, 344 ], quote.data.fetch("lines").sole.values_at("total_excl_tax_cents", "tax_cents")
      assert_equal delivery.fetch(:mode), quote.data.dig("delivery", "mode")
      assert_invariants quote
    end
    with_code = calculate(lines: [ line(quantity: 4) ], promotion: promotion(fixed: 700))
    assert_equal [ 400, 700, 0, 5900 ], with_code.data.fetch("totals").values_at(
      "quantity_discount_cents", "promotion_discount_cents", "shipping_cents", "total_cents")
    assert_error(:destination_not_allowed) { calculate(lines: [ line(quantity: 4) ], delivery: home.merge(country_code: "BE")) }
  end

  test "mixed carts get free shipping only for exactly four paillettes sachets under the loyalty rule" do
    home = @delivery.merge(mode: "home", relay_reference: nil)
    other = line(product_id: 2, sku: "SVL-COMP-100", unit_price_cents: 2250)
    lines = [ line(quantity: 4), other ]
    assert_equal [ 400, 8850, 0, 8850 ], calculate(lines: lines, delivery: home).data.fetch("totals").values_at(
      "quantity_discount_cents", "products_after_discount_cents", "shipping_cents", "total_cents")
    assert_equal 0, calculate(lines: lines, promotion: promotion(fixed: 3000)).data.dig("totals", "shipping_cents")
    assert_equal 350, calculate(lines: [ line(quantity: 3), other ], promotion: promotion(fixed: 3000)).data.dig("totals", "shipping_cents")
    [ [ line(quantity: 3), other ], [ line(quantity: 5), other ], [ other.merge(quantity: 4) ],
      [ other.merge(sku: "SVL-SPIRATHLON-110", quantity: 4) ], [ line(quantity: 5) ], [ line(quantity: 8) ] ].each do |ineligible|
      quote = calculate(lines: ineligible, delivery: home)
      assert_equal [ 0, 590 ], quote.data.fetch("totals").values_at("quantity_discount_cents", "shipping_cents")
    end
  end

  test "other SKUs and mixed assortments cannot qualify for the paillettes lot" do
    other = line(product_id: 2, sku: "SVL-COMP-100", unit_price_cents: 2250, quantity: 10)
    quote = calculate(lines: [ other ])
    assert_equal 0, quote.data.dig("totals", "quantity_discount_cents")
    quote = calculate(lines: [ line(quantity: 5), other.merge(quantity: 5) ])
    assert_equal 20000, quote.data.dig("totals", "total_cents")
    assert_equal 0, quote.data.dig("totals", "quantity_discount_cents")
    quote = calculate(lines: [ line(quantity: 10), other.merge(quantity: 1) ])
    assert_equal [ 2500, 0 ], quote.data.fetch("lines").map { |item| item.fetch("discount_cents") }
    assert_equal 17250, quote.data.dig("totals", "total_cents")
    assert_invariants quote
  end

  test "codes apply after lot pricing and are allocated against reduced line amounts" do
    lines = [ line(quantity: 10), line(product_id: 2, sku: "SVL-COMP-100", unit_price_cents: 2250) ]
    quote = calculate(lines: lines, promotion: promotion(percent: "10"))
    assert_equal [ 2500, 1725, 4225, 15525 ], quote.data.fetch("totals").values_at(
      "quantity_discount_cents", "promotion_discount_cents", "discount_cents", "total_cents")
    assert_equal [ 4000, 225 ], quote.data.fetch("lines").map { |item| item.fetch("discount_cents") }
    assert_equal 2500, quote.data.dig("promotion", "quantity_discount_cents")
    assert_invariants quote
    [ promotion(fixed: 500), promotion(fixed: 50000), promotion(percent: "100") ].each do |promo|
      assert_invariants calculate(lines: lines, promotion: promo)
    end
    assert_error(:insufficient_subtotal) do
      calculate(lines: [ line(quantity: 10) ], promotion: promotion(fixed: 1, minimum_subtotal_cents: 16000))
    end
    quote = calculate(lines: [ line(quantity: 10) ], promotion: promotion(fixed: 1, minimum_subtotal_cents: 15000))
    assert_equal 14999, quote.data.dig("totals", "total_cents")
  end

  test "Corsica tax is extracted from the reduced lot price" do
    lines = [ line(quantity: 10) ]
    quote = calculate(lines: lines, fiscal: @policy.fiscal_for(country_code: "FR", department_code: "2A"),
      delivery: @delivery.merge(department_code: "2A"))
    assert_equal [ 15000, 14691, 309 ], quote.data.fetch("lines").sole.values_at("net_cents", "total_excl_tax_cents", "tax_cents")
    assert_invariants quote
  end

  test "fixed discounts and percentages are applied only to products" do
    fixed = calculate(promotion: promotion(fixed: 500))
    percent = calculate(promotion: promotion(percent: "10"))
    assert_equal [ 500, 1250, 350 ], fixed.data.fetch("totals").values_at("discount_cents", "products_after_discount_cents", "shipping_cents")
    assert_equal [ 175, 1575, 350 ], percent.data.fetch("totals").values_at("discount_cents", "products_after_discount_cents", "shipping_cents")
    assert_invariants fixed
    assert_invariants percent
  end

  test "fractional percentages preserve arbitrary accepted decimal precision and round half up" do
    [ [ "12.5", 100, 13 ], [ "12.5", 200, 25 ], [ "50", 1, 1 ],
      [ "49.99999999999999999999999999999999999999999999999", 1, 0 ],
      [ "50.00000000000000000000000000000000000000000000001", 1, 1 ], [ "0.000000000001", 100, 0 ] ].each do |percent, price, expected|
      result = calculate(lines: [ line(unit_price_cents: price) ], promotion: promotion(percent: percent))
      assert_equal expected, result.data.dig("totals", "discount_cents"), percent
      assert_invariants result
    end
    result = calculate(promotion: promotion(percent: BigDecimal("12.50")))
    assert_equal "12.5", result.data.dig("promotion", "discount_percent")
  end

  test "largest remainders break ties by product ID and preserve zero value lines" do
    lines = [ line(product_id: 30, sku: "C", unit_price_cents: 1),
      line(product_id: 10, sku: "A", unit_price_cents: 1), line(product_id: 20, sku: "B", unit_price_cents: 1),
      line(product_id: 40, sku: "Z", unit_price_cents: 0) ]
    result = calculate(lines: lines, promotion: promotion(fixed: 2))
    assert_equal [ [ 10, 1 ], [ 20, 1 ], [ 30, 0 ], [ 40, 0 ] ], result.data.fetch("lines").map { |item| item.values_at("product_id", "discount_cents") }
    assert_equal result.canonical_json, calculate(lines: lines.reverse, promotion: promotion(fixed: 2)).canonical_json
    assert_invariants result
  end

  test "allocation is proportional to gross amounts including quantities" do
    lines = [ line(product_id: 1, sku: "A", unit_price_cents: 100, quantity: 3),
      line(product_id: 2, sku: "B", unit_price_cents: 200, quantity: 1) ]
    result = calculate(lines: lines, promotion: promotion(fixed: 7))
    assert_equal [ 4, 3 ], result.data.fetch("lines").map { |item| item.fetch("discount_cents") }
    assert_invariants result
  end

  test "fixed discounts are capped and 100 percent never discounts shipping" do
    [ promotion(fixed: 50_000), promotion(percent: "100") ].each do |promo|
      result = calculate(promotion: promo)
      assert_equal [ 1750, 0, 350, 350 ], result.data.fetch("totals").values_at("discount_cents", "products_after_discount_cents", "shipping_cents", "total_cents")
      assert_invariants result
    end
    zero = calculate(lines: [ line(unit_price_cents: 0) ], promotion: promotion(percent: "100"))
    assert_equal 0, zero.data.dig("totals", "discount_cents")
    assert_invariants zero
  end

  test "minimum is checked before discount with equality admitted" do
    promo = promotion(fixed: 1, minimum_subtotal_cents: 6000)
    result = calculate(lines: [ line(unit_price_cents: 6000) ], promotion: promo)
    assert_equal 5999, result.data.dig("totals", "products_after_discount_cents")
    assert_equal 350, result.data.dig("totals", "shipping_cents")
    assert_equal 6349, result.data.dig("totals", "total_cents")
    assert_error(:insufficient_subtotal) { calculate(lines: [ line(unit_price_cents: 5999) ], promotion: promo) }
  end

  test "relay thresholds are inclusive and home remains paid" do
    [ [ 5999, 350 ], [ 6000, 0 ], [ 6001, 0 ] ].each do |subtotal, expected|
      assert_equal expected, calculate(lines: [ line(unit_price_cents: subtotal) ]).data.dig("totals", "shipping_cents")
    end
    result = calculate(lines: [ line(unit_price_cents: 17500) ], delivery: @delivery.merge(mode: "home", relay_reference: nil))
    assert_equal 590, result.data.dig("totals", "shipping_cents")
    assert_equal 18090, result.data.dig("totals", "total_cents")
  end

  test "unavailable destinations modes and absent policies fail explicitly" do
    [ @delivery.merge(country_code: "BE"), @delivery.merge(department_code: "971"),
      @delivery.except(:department_code) ].each do |delivery|
      assert_error(:destination_not_allowed) { calculate(delivery: delivery) }
    end
    assert_error(:unavailable_delivery_mode) { calculate(delivery: @delivery.merge(mode: "express")) }
    [ nil, {}, "21J-v1" ].each { |policy| assert_error(:invalid_policy) { calculate(policy: policy) } }
    config = @policy.configuration.deep_dup
    config["promotions"]["minimum_basis"] = "products_after_discount"
    assert_error(:invalid_policy) { calculate(policy: CommercialPolicy.new(config)) }
    assert_error(:invalid_delivery) { calculate(delivery: @delivery.merge(mode: "home")) }
    assert_raises(CommercialPolicy::CheckoutDisabled) { @policy.assert_checkout_enabled! }
  end

  test "fiscal configuration must be complete explicit and structurally consistent" do
    [ nil, {}, fiscal_for([ line ]).except(:shipping), fiscal_for([ line ]).merge(products: {}) ].each do |fiscal|
      assert_error(:invalid_fiscal) { calculate(fiscal: fiscal) }
    end
    [ nil, "550", 5.5, -1, 10001 ].each do |rate|
      fiscal = fiscal_for([ line ])
      fiscal[:shipping][:rate_bps] = rate
      assert_error(:invalid_fiscal) { calculate(fiscal: fiscal) }
    end
    fiscal = fiscal_for([ line ]).merge(validation_state: "validated")
    assert_error(:invalid_fiscal) { calculate(fiscal: fiscal) }
  end

  test "multiple product rates and a distinct shipping treatment are supplied explicitly" do
    lines = [ line, line(product_id: 2, sku: "OTHER", unit_price_cents: 1200, quantity: 2) ]
    fiscal = fiscal_for(lines, rates: [ 550, 2000 ], shipping_rate: 1000)
    fiscal[:shipping][:classification] = "technical_distinct_service"
    result = calculate(lines: lines, fiscal: fiscal, promotion: promotion(fixed: 123))
    assert_equal [ 550, 1000, 2000 ], result.data.fetch("tax_breakdown").map { |group| group.fetch("tax_rate_bps") }
    assert_equal "technical_distinct_service", result.data.dig("fiscal", "shipping", "classification")
    assert_equal 1000, result.data.dig("delivery", "tax_rate_bps")
    assert_invariants result
  end

  test "tax is rounded once per whole net commercial line and halves round up" do
    lines = [ line(unit_price_cents: 1, quantity: 2) ]
    result = calculate(lines: lines, fiscal: fiscal_for(lines, rates: [ 10000 ]))
    assert_equal [ 2, 1, 1 ], result.data.fetch("lines").first.values_at("net_cents", "total_excl_tax_cents", "tax_cents")
    single = calculate(lines: [ line(unit_price_cents: 1) ], fiscal: fiscal_for([ line ], rates: [ 10000 ]))
    assert_equal [ 1, 0 ], single.data.fetch("lines").first.values_at("total_excl_tax_cents", "tax_cents")
    assert_invariants result
  end

  test "zero and sub minimum amounts are identified without changing the cents" do
    # Synthetic unit-test fixture only: no extra rate is proposed or published.
    # With the real 21J relay rate a 100% discount still leaves 350 cents payable.
    config = @policy.configuration.deep_dup
    config["version"] = "technical-zero-shipping-fixture"
    config["delivery"]["relay"]["customer_price_cents"] = 0
    policy = CommercialPolicy.new(config)
    [ [ 0, "zero_total", false ], [ 49, "below_minimum", false ], [ 50, "eligible_amount", true ] ].each do |price, status, payable|
      result = calculate(lines: [ line(unit_price_cents: price) ], policy: policy)
      assert_equal price, result.data.dig("totals", "total_cents")
      assert_equal status, result.data.dig("payment", "amount_status")
      assert_equal payable, result.amount_payable?
      assert_equal false, result.data.dig("payment", "checkout_enabled")
      assert_invariants result
    end
    assert_error(:invalid_payment_minimum) { calculate(payment_minimum_cents: 0) }
  end

  test "overflows are refused on unit quantity gross subtotal and total including shipping" do
    max = CommercialMoney::MAX_CENTS
    [ [ line(unit_price_cents: max + 1) ], [ line(unit_price_cents: max, quantity: 2) ],
      [ line(quantity: max + 1, unit_price_cents: 0) ],
      [ line(unit_price_cents: max), line(product_id: 2, sku: "SECOND", unit_price_cents: 1) ] ].each do |lines|
      assert_raises(CalculateCommercialCheckout::Invalid) { calculate(lines: lines) }
    end
    assert_raises(CalculateCommercialCheckout::Invalid) do
      calculate(lines: [ line(unit_price_cents: max) ], delivery: @delivery.merge(mode: "home", relay_reference: nil))
    end
    assert_equal max, calculate(lines: [ line(unit_price_cents: max) ]).data.dig("totals", "total_cents")
  end

  test "invalid line structures duplicate keys float amounts and multiple promotions are refused" do
    [ nil, [], [ line(quantity: "1") ], [ line(quantity: 0) ], [ line(unit_price_cents: 17.50) ],
      [ line, line ], [ line, line(product_id: 2) ], [ line(sku: "") ],
      [ line.merge("quantity" => 2) ] ].each do |lines|
      assert_raises(CalculateCommercialCheckout::Invalid) { calculate(lines: lines) }
    end
    [ [ promotion(fixed: 1), promotion(fixed: 2) ], promotion(percent: 12.5), promotion(fixed: 0),
      promotion(percent: "101"), promotion(percent: "10", fixed: 1) ].each do |promo|
      assert_raises(CalculateCommercialCheckout::Invalid) { calculate(promotion: promo) }
    end
  end

  test "promotion activation dates and server usage observations follow 21H without reserving" do
    promo = promotion(percent: "10", starts_at: @now.iso8601, ends_at: (@now + 60).iso8601)
    assert calculate(promotion: promo).amount_payable?
    assert_error(:not_started) { calculate(promotion: promo, at: @now - 1) }
    assert_error(:expired) { calculate(promotion: promo, at: @now + 60) }
    assert_error(:inactive_code) { calculate(promotion: promo.merge(active: false)) }
    assert_error(:invalid_promotion) { calculate(promotion: promo, at: nil) }
    quota = promotion(fixed: 1, max_uses: 1).merge(confirmed_uses: 1)
    assert_error(:quota_reached) { calculate(promotion: quota) }
    assert calculate(promotion: quota.merge(confirmed_uses: 0)).amount_payable?
    once = promotion(fixed: 1, once_per_customer: true).merge(customer_already_used: false)
    assert_error(:customer_required) { calculate(promotion: once) }
    result = calculate(promotion: once, customer_email: " Client@Example.COM ")
    assert_equal "client@example.com", result.data.dig("promotion", "customer_email")
    assert_error(:already_used) { calculate(promotion: once.merge(customer_already_used: true), customer_email: "client@example.com") }
  end

  test "canonical fingerprint is independent of hash and line order and render time" do
    lines = [ line, line(product_id: 2, sku: "SECOND", unit_price_cents: 2250) ]
    first = calculate(lines: lines)
    shuffled = lines.reverse.map { |item| item.to_a.reverse.to_h }
    fiscal = fiscal_for(lines).to_a.reverse.to_h
    second = calculate(lines: shuffled, fiscal: fiscal, delivery: @delivery.to_a.reverse.to_h, at: @now + 3600)
    assert_equal first.canonical_json, second.canonical_json
    assert_equal first.quote_digest, second.quote_digest
    assert_match(/\A[a-f0-9]{64}\z/, first.quote_digest)
    assert_equal first.quote_digest, Digest::SHA256.hexdigest(first.canonical_json)
    assert_not_equal first.quote_digest, calculate(lines: [ line(unit_price_cents: 1751), lines.last ]).quote_digest
    assert_not_equal first.quote_digest, calculate(lines: lines, delivery: @delivery.merge(relay_reference: "000043")).quote_digest
    assert_not_equal first.quote_digest, calculate(lines: lines, fiscal: fiscal_for(lines, shipping_rate: 2000)).quote_digest
    assert_not_equal first.quote_digest, calculate(lines: lines, promotion: promotion(fixed: 1)).quote_digest
  end

  test "outputs and snapshot attributes are deeply immutable without mutating caller inputs" do
    lines, fiscal, promo = [ line ], fiscal_for([ line ]), promotion(percent: "10")
    before = Marshal.dump([ lines, fiscal, promo, @delivery ])
    result = calculate(lines: lines, fiscal: fiscal, promotion: promo)
    assert_equal before, Marshal.dump([ lines, fiscal, promo, @delivery ])
    assert_raises(FrozenError) { result.data.fetch("lines").first["name"].replace("Changed") }
    assert_raises(FrozenError) { result.data.fetch("lines") << {} }
    assert_raises(FrozenError) { result.order_attributes["fiscal_snapshot"]["version"] = "changed" }
    assert_raises(FrozenError) { result.item_attributes.first["discount_cents"] = 0 }
    assert_raises(FrozenError) { result.canonical_json.replace("{}") }
    lines.first[:name].replace("Caller can still edit inputs")
    assert_equal "Paillettes 100 g", result.data.fetch("lines").first.fetch("name")
  end

  test "pure simulation issues no SQL jobs or network calls" do
    # Resolve autoloads before observing just the calculator call.
    CalculateCommercialCheckout; CommercialMoney; CommercialQuote
    sql = []
    listener = ->(event) { sql << event.payload.fetch(:sql) }
    assert_no_enqueued_jobs do
      ActiveSupport::Notifications.subscribed(listener, "sql.active_record") do
        Stripe::Checkout::Session.stub(:create, ->(*) { flunk "Unexpected Stripe request" }) { calculate }
      end
    end
    assert_empty sql
  end

  test "reproducible generated baskets preserve every financial invariant and order independence" do
    random = Random.new(21_011)
    160.times do
      lines = Array.new(random.rand(1..6)) do |index|
        line(product_id: index + 1, sku: "GENERATED-#{index}", unit_price_cents: random.rand(0..20000), quantity: random.rand(1..15))
      end
      rates = Array.new(lines.size) { [ 0, 550, 1000, 2000, 10000 ].sample(random: random) }
      fiscal = fiscal_for(lines, rates: rates, shipping_rate: [ 0, 550, 2000 ].sample(random: random))
      promo = random.rand(2).zero? ? promotion(fixed: random.rand(1..300_000)) : promotion(percent: [ "0.125", "12.5", "33.333333333333333333333333", "50", "100" ].sample(random: random))
      first = calculate(lines: lines, fiscal: fiscal, promotion: promo)
      second = calculate(lines: lines.shuffle(random: random), fiscal: fiscal, promotion: promo)
      assert_equal first.quote_digest, second.quote_digest
      assert_invariants first
    end
  end

  private

  def line(**overrides)
    { product_id: 1, sku: "SVL-PAIL-S100", name: "Paillettes 100 g", unit_price_cents: 1750, quantity: 1 }.merge(overrides)
  end

  def fiscal_for(lines, rates: nil, shipping_rate: 550)
    rule = { reference: "technical-hypothesis-21J", validation_state: "pending_validation" }
    products = (lines.is_a?(Array) ? lines : []).filter_map.with_index do |item, index|
      [ item[:sku], rule.merge(rate_bps: rates ? rates.fetch(index) : 550) ] if item.is_a?(Hash)
    end.to_h
    { version: "hypothesis-21J", reference: "docs/VALIDATION_FISCALE_21J.md", validation_state: "pending_validation",
      products: products, shipping: rule.merge(rate_bps: shipping_rate, classification: "accessory_to_goods_sale_hypothesis") }
  end

  def promotion(percent: nil, fixed: nil, **overrides)
    { active: true, snapshot: { code: "TEST", currency: "EUR", discount_percent: percent, fixed_amount_cents: fixed,
      minimum_subtotal_cents: nil, max_uses: nil, once_per_customer: false, starts_at: nil, ends_at: nil }.merge(overrides) }
  end

  def calculate(**overrides)
    lines = overrides.fetch(:lines, [ line ])
    CalculateCommercialCheckout.new(**{ lines: lines, policy: @policy, delivery: @delivery, fiscal: fiscal_for(lines),
      payment_minimum_cents: 50, at: @now }.merge(overrides)).call
  end

  def assert_error(code)
    error = assert_raises(CalculateCommercialCheckout::Invalid) { yield }
    assert_equal code, error.code
  end

  def assert_invariants(result)
    data, totals = result.data, result.data.fetch("totals")
    lines, delivery = data.fetch("lines"), data.fetch("delivery")
    assert_operator totals.fetch("discount_cents"), :>=, 0
    assert_operator totals.fetch("discount_cents"), :<=, totals.fetch("subtotal_cents")
    assert_equal totals.fetch("subtotal_cents"), lines.sum { |item| item.fetch("gross_cents") }
    assert_equal totals.fetch("discount_cents"), lines.sum { |item| item.fetch("discount_cents") }
    assert_equal totals.fetch("products_after_discount_cents"), lines.sum { |item| item.fetch("net_cents") }
    assert_equal totals.fetch("subtotal_cents") - totals.fetch("discount_cents") + totals.fetch("shipping_cents"), totals.fetch("total_cents")
    assert_equal totals.fetch("total_cents"), totals.fetch("total_excl_tax_cents") + totals.fetch("tax_cents")
    (lines + [ delivery ]).each do |component|
      assert_operator component.fetch("net_cents"), :>=, 0
      assert_equal component.fetch("net_cents"), component.fetch("total_excl_tax_cents") + component.fetch("tax_cents")
      expected_ht = Rational(component.fetch("net_cents") * 10000, 10000 + component.fetch("tax_rate_bps")).round(half: :up)
      assert_equal expected_ht, component.fetch("total_excl_tax_cents")
    end
    data.fetch("tax_breakdown").each do |group|
      components = (lines + [ delivery ]).select { |component| component.fetch("tax_rate_bps") == group.fetch("tax_rate_bps") }
      %w[net_cents total_excl_tax_cents tax_cents].each { |key| assert_equal components.sum { |component| component.fetch(key) }, group.fetch(key) }
    end
    assert_equal totals.fetch("total_cents"), data.fetch("tax_breakdown").sum { |group| group.fetch("net_cents") }
  end
end
