class CreatePromotionCodes < ActiveRecord::Migration[8.1]
  def change
    create_table :promotion_codes do |t|
      t.string :code, null: false
      t.decimal :discount_percent
      t.integer :fixed_amount_cents
      t.datetime :starts_at
      t.datetime :ends_at
      t.integer :minimum_subtotal_cents
      t.integer :max_uses
      t.boolean :once_per_customer, default: false, null: false
      t.boolean :active, default: false, null: false
      t.timestamps
    end
    add_index :promotion_codes, "lower(code)", unique: true
    add_check_constraint :promotion_codes,
      "(discount_percent > 0 AND discount_percent <= 100 AND fixed_amount_cents IS NULL) OR " \
      "(discount_percent IS NULL AND fixed_amount_cents > 0)", name: "promotion_codes_one_discount"
    add_check_constraint :promotion_codes,
      "discount_percent IS NOT NULL OR fixed_amount_cents IS NOT NULL", name: "promotion_codes_discount_required"
    add_check_constraint :promotion_codes,
      "minimum_subtotal_cents IS NULL OR minimum_subtotal_cents >= 0", name: "promotion_codes_nonnegative_minimum"
    add_check_constraint :promotion_codes,
      "max_uses IS NULL OR max_uses > 0", name: "promotion_codes_positive_quota"
    add_check_constraint :promotion_codes,
      "starts_at IS NULL OR ends_at IS NULL OR ends_at > starts_at", name: "promotion_codes_valid_period"

    create_table :promotion_code_redemptions do |t|
      t.references :promotion_code, null: false, foreign_key: true
      t.references :order, null: false, foreign_key: true, index: { unique: true }
      t.string :customer_email, null: false
      t.integer :discount_cents, null: false
      t.jsonb :promotion_snapshot, null: false
      t.datetime :confirmed_at, null: false
      t.timestamps
    end
    add_index :promotion_code_redemptions, [ :promotion_code_id, :customer_email ], name: "index_promotion_redemptions_on_code_and_email"
    add_check_constraint :promotion_code_redemptions, "discount_cents >= 0", name: "promotion_redemptions_nonnegative_discount"
  end
end
