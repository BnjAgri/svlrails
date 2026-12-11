class AddCommercialSnapshots < ActiveRecord::Migration[8.1]
  def change
    change_table :orders do |t|
      t.string :commercial_version
      t.string :currency
      t.string :pricing_policy_version
      t.string :quote_digest, limit: 64
      t.jsonb :fiscal_snapshot
      t.jsonb :promotion_snapshot
      t.jsonb :delivery_snapshot
      t.jsonb :tax_breakdown
    end

    change_table :order_items do |t|
      t.string :product_sku
      t.integer :discount_cents
      t.integer :tax_rate_bps
      t.integer :total_excl_tax_cents
      t.integer :tax_cents
    end

    # NULL version is the untouched historical contract. No defaults/backfill.
    add_check_constraint :orders, <<~SQL.squish, name: "orders_commercial_snapshot"
      commercial_version IS NULL OR (
        btrim(commercial_version) <> '' AND
        pricing_policy_version IS NOT NULL AND btrim(pricing_policy_version) <> '' AND
        currency IS NOT NULL AND currency = 'EUR' AND
        quote_digest IS NOT NULL AND quote_digest ~ '^[a-f0-9]{64}$' AND
        fiscal_snapshot IS NOT NULL AND jsonb_typeof(fiscal_snapshot) = 'object' AND
        delivery_snapshot IS NOT NULL AND jsonb_typeof(delivery_snapshot) = 'object' AND
        tax_breakdown IS NOT NULL AND jsonb_typeof(tax_breakdown) = 'array' AND
        (promotion_snapshot IS NULL OR jsonb_typeof(promotion_snapshot) = 'object') AND
        subtotal_cents >= 0 AND discount_cents >= 0 AND shipping_cents >= 0 AND
        discount_cents <= subtotal_cents AND
        total_cents::bigint = subtotal_cents::bigint - discount_cents + shipping_cents
      )
    SQL
    add_check_constraint :order_items, <<~SQL.squish, name: "order_items_commercial_snapshot"
      (product_sku IS NULL AND discount_cents IS NULL AND tax_rate_bps IS NULL AND
       total_excl_tax_cents IS NULL AND tax_cents IS NULL) OR (
        product_sku IS NOT NULL AND btrim(product_sku) <> '' AND
        discount_cents IS NOT NULL AND tax_rate_bps IS NOT NULL AND
        total_excl_tax_cents IS NOT NULL AND tax_cents IS NOT NULL AND
        quantity > 0 AND unit_price_cents >= 0 AND
        unit_price_cents::bigint * quantity <= 2147483647 AND
        discount_cents >= 0 AND discount_cents <= unit_price_cents::bigint * quantity AND
        tax_rate_bps BETWEEN 0 AND 10000 AND total_excl_tax_cents >= 0 AND tax_cents >= 0 AND
        total_excl_tax_cents::bigint + tax_cents = unit_price_cents::bigint * quantity - discount_cents
      )
    SQL
  end
end
