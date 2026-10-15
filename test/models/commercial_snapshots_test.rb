require "test_helper"

class CommercialSnapshotsTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  ORDER_FIELDS = %w[commercial_version currency pricing_policy_version quote_digest fiscal_snapshot promotion_snapshot delivery_snapshot tax_breakdown].freeze
  ITEM_FIELDS = %w[product_sku discount_cents tax_rate_bps total_excl_tax_cents tax_cents].freeze

  setup do
    @product = Product.create!(name: "Historical product", slug: "commercial-snapshot", sku: "SNAPSHOT", price_cents: 1750)
    rule = { rate_bps: 550, reference: "technical-hypothesis", validation_state: "pending_validation" }
    @quote = CalculateCommercialCheckout.new(
      lines: [ { product_id: @product.id, sku: @product.sku, name: @product.name, unit_price_cents: @product.price_cents, quantity: 2 } ],
      policy: CommercialPolicy.load, delivery: { mode: "relay", country_code: "FR", department_code: "84", relay_reference: "000042" },
      fiscal: { version: "test-v1", reference: "technical-only", validation_state: "pending_validation",
        products: { @product.sku => rule }, shipping: rule.merge(classification: "accessory_hypothesis") },
      payment_minimum_cents: 50).call
  end

  test "legacy orders and lines retain nullable snapshots without fabricated tax data" do
    order = orders(:guest)
    before = order.attributes.except(*ORDER_FIELDS)
    assert ORDER_FIELDS.all? { |field| order[field].nil? }
    item = order.order_items.create!(product: @product, quantity: 2, unit_price_cents: 1200)
    assert ITEM_FIELDS.all? { |field| item[field].nil? }
    @product.update!(price_cents: 9999, name: "Changed", active: false)
    assert_equal before, order.reload.attributes.except(*ORDER_FIELDS)
    assert_equal 1200, item.reload.unit_price_cents
    assert_equal "Historical product", item.product_name
    assert item.update(quantity: 3)
    assert_nil item.reload.tax_cents
    assert order.update(status: :paid)
    assert_nil order.reload.commercial_version
  end

  test "existing checkout creates the same amounts jobs and designation without commercial snapshots" do
    order = orders(:guest).dup
    attempt = CheckoutAttempt.create!(token: "legacy-commercial-compatibility", session_digest: "snapshot-owner")
    CalculateCommercialCheckout.stub(:new, ->(*) { flunk "Legacy checkout must not invoke the new calculator" }) do
      assert_enqueued_jobs 2 do
        CheckoutOrder.new(order: order, cart: { @product.id.to_s => 2 }, attempt: attempt, session_digest: "snapshot-owner").call
      end
    end
    assert_equal [ 3500, 0, 0, 3500 ], order.reload.attributes.values_at("subtotal_cents", "discount_cents", "shipping_cents", "total_cents")
    assert ORDER_FIELDS.all? { |field| order[field].nil? }
    item = order.order_items.sole
    assert ITEM_FIELDS.all? { |field| item[field].nil? }
    assert_equal "Historical product", item.product_name
    @product.update!(price_cents: 9999, active: false)
    replay = CheckoutOrder.new(order: orders(:guest).dup, cart: {}, attempt: attempt, session_digest: "snapshot-owner").call
    assert_equal order.id, replay.id
    assert_equal 3500, replay.total_cents
  end

  test "snapshot attributes can be persisted explicitly in test and remain independent of catalogue" do
    order, item = persist_quote
    original = [ order.attributes, item.attributes, @quote.quote_digest ]
    @product.update!(name: "Renamed", sku: "RENAMED-SKU", price_cents: 9999, active: false)
    assert_equal original, [ order.reload.attributes, item.reload.attributes, @quote.quote_digest ]
    assert_equal "SNAPSHOT", item.product_sku
    assert_equal "Historical product", item.display_product_name
    assert_equal "000042", order.delivery_snapshot.fetch("relay_reference")
    assert_equal @quote.data.dig("totals", "total_cents"), order.total_cents
    assert_equal order.total_cents, order.tax_breakdown.sum { |group| group.fetch("total_excl_tax_cents") + group.fetch("tax_cents") }
    assert_equal @quote.quote_digest, order.quote_digest
    assert_equal 550, item.tax_rate_bps
    assert_not order.fiscal_snapshot["validation_state"] == "validated"
  end

  test "commercial history is readonly while status transitions remain available" do
    order, item = persist_quote
    assert order.update(status: :paid)
    assert_raises(ActiveRecord::ReadonlyAttributeError) { order.quote_digest = "a" * 64 }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { order.fiscal_snapshot = {} }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { order.commercial_version = nil }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { item.product_sku = "NEW" }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { item.discount_cents = 1 }
    assert_not order.update(subtotal_cents: 9999, total_cents: 10389)
    assert_not item.update(quantity: 3)
    assert_not item.update(unit_price_cents: 1)
  end

  test "changing or expiring the promotion never recalculates persisted snapshots" do
    now = Time.iso8601("2026-10-15T12:00:00Z")
    promotion = PromotionCode.create!(code: "HISTORIQUE", discount_percent: "12.5", active: true, ends_at: now + 60)
    quote = CalculateCommercialCheckout.new(lines: @quote.data.fetch("lines"), policy: CommercialPolicy.load,
      delivery: @quote.data.fetch("delivery"), fiscal: @quote.data.fetch("fiscal"), payment_minimum_cents: 50,
      promotion: { active: promotion.active?, snapshot: promotion.commercial_snapshot }, at: now).call
    order, item = persist_quote(quote)
    original = [ order.attributes, item.attributes ]
    promotion.update!(active: false, discount_percent: "50", ends_at: now - 60)
    assert_equal original, [ order.reload.attributes, item.reload.attributes ]
    assert_equal "12.5", order.promotion_snapshot.fetch("discount_percent")
    assert_equal 438, order.discount_cents
    assert_equal 438, item.discount_cents
    assert_equal 3452, order.total_cents
  end

  test "models refuse incomplete or inconsistent commercial snapshots" do
    attributes = @quote.order_attributes
    [ { "fiscal_snapshot" => nil }, { "tax_breakdown" => [] }, { "quote_digest" => "invalid" },
      { "commercial_version" => "" }, { "currency" => "USD" }, { "total_cents" => 9999 },
      { "discount_cents" => 3501 }, { "delivery_snapshot" => {} } ].each do |override|
      order = orders(:guest).dup
      order.assign_attributes(attributes.merge(override))
      assert_not order.valid?, override.inspect
    end
    [ { "tax_cents" => nil }, { "discount_cents" => 3501 }, { "tax_rate_bps" => 10001 },
      { "total_excl_tax_cents" => 0 } ].each do |override|
      item = orders(:guest).order_items.build(@quote.item_attributes.first.merge(override))
      assert_not item.valid?, override.inspect
    end
  end

  test "SQL constraints reject partial snapshots or inconsistent money when model validation is bypassed" do
    assert_raises(ActiveRecord::StatementInvalid) do
      Order.transaction(requires_new: true) do
        Order.where(id: orders(:guest).id).update_all(commercial_version: "21K-v1")
      end
    end
    order, item = persist_quote
    assert_raises(ActiveRecord::StatementInvalid) do
      Order.transaction(requires_new: true) { Order.where(id: order.id).update_all(total_cents: 1) }
    end
    assert_raises(ActiveRecord::StatementInvalid) do
      OrderItem.transaction(requires_new: true) { OrderItem.where(id: item.id).update_all(tax_cents: nil) }
    end
    assert_raises(ActiveRecord::StatementInvalid) do
      OrderItem.transaction(requires_new: true) { OrderItem.where(id: item.id).update_all(quantity: 2_147_483_647) }
    end
  end

  private

  def persist_quote(quote = @quote)
    order = orders(:guest).dup
    order.assign_attributes(quote.order_attributes)
    order.save!
    item = order.order_items.create!(quote.item_attributes.sole)
    [ order, item ]
  end
end
