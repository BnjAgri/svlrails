class CreatePricingRules < ActiveRecord::Migration[8.1]
  def change
    create_table :pricing_rules do |t|
      t.references :product, null: true, foreign_key: true
      t.integer :min_quantity
      t.integer :min_amount_cents
      t.decimal :discount_percent
      t.integer :fixed_price_cents
      t.boolean :active, default: true, null: false

      t.timestamps
    end
  end
end
