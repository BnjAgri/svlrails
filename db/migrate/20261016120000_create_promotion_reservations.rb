class CreatePromotionReservations < ActiveRecord::Migration[8.1]
  def change
    create_table :promotion_reservations do |t|
      t.references :promotion_code, null: false, foreign_key: true
      t.references :order, null: false, foreign_key: true, index: { unique: true }
      t.references :promotion_code_redemption, foreign_key: true, index: { unique: true }
      t.string :customer_email, null: false
      t.integer :discount_cents, null: false
      t.jsonb :promotion_snapshot, null: false
      t.string :status, null: false, default: "held"
      t.datetime :held_at, null: false
      t.datetime :confirmed_at
      t.datetime :released_at
      t.datetime :reviewed_at
      t.datetime :check_after
      t.text :reason
      t.jsonb :release_proof
      t.timestamps
    end

    add_index :promotion_reservations, [ :promotion_code_id, :customer_email ],
      where: "status IN ('held', 'review')", name: "index_promotion_reservations_on_blocking_email"
    add_index :promotion_reservations, :check_after,
      where: "status IN ('held', 'review')", name: "index_promotion_reservations_due_for_check"
    add_check_constraint :promotion_reservations, "discount_cents >= 0", name: "promotion_reservations_nonnegative_discount"
    add_check_constraint :promotion_reservations,
      "customer_email = lower(btrim(customer_email)) AND customer_email <> ''", name: "promotion_reservations_normalized_email"
    add_check_constraint :promotion_reservations,
      "jsonb_typeof(promotion_snapshot) = 'object' AND promotion_snapshot <> '{}'::jsonb", name: "promotion_reservations_snapshot_object"
    add_check_constraint :promotion_reservations, <<~SQL.squish, name: "promotion_reservations_state"
      (status = 'held' AND confirmed_at IS NULL AND released_at IS NULL AND reviewed_at IS NULL AND reason IS NULL)
      OR (status = 'confirmed' AND confirmed_at IS NOT NULL AND released_at IS NULL)
      OR (status = 'released' AND confirmed_at IS NULL AND released_at IS NOT NULL AND reason IS NOT NULL AND btrim(reason) <> '')
      OR (status = 'review' AND confirmed_at IS NULL AND reviewed_at IS NOT NULL AND reason IS NOT NULL AND btrim(reason) <> '')
    SQL
    add_check_constraint :promotion_reservations,
      "(status = 'confirmed') = (promotion_code_redemption_id IS NOT NULL)", name: "promotion_reservations_confirmed_ledger"
    add_check_constraint :promotion_reservations, <<~SQL.squish, name: "promotion_reservations_release_proof"
      (released_at IS NULL AND release_proof IS NULL) OR
      (released_at IS NOT NULL AND release_proof IS NOT NULL AND jsonb_typeof(release_proof) = 'object' AND release_proof <> '{}'::jsonb)
    SQL
    add_check_constraint :promotion_reservations, <<~SQL.squish, name: "promotion_reservations_transition_dates"
      (confirmed_at IS NULL OR confirmed_at >= held_at) AND
      (released_at IS NULL OR released_at >= held_at) AND
      (reviewed_at IS NULL OR reviewed_at >= held_at)
    SQL
  end
end
