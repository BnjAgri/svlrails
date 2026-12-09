class CreateOrderShippingHolds < ActiveRecord::Migration[8.1]
  def change
    create_table :order_shipping_holds do |t|
      t.references :order, null: false, foreign_key: true
      t.references :blocked_by, null: false, foreign_key: { to_table: :users }
      t.references :released_by, foreign_key: { to_table: :users }
      t.datetime :released_at
      t.timestamps

      t.index :order_id, unique: true, where: "released_at IS NULL", name: "index_order_shipping_holds_on_active_order"
      t.check_constraint "(released_at IS NULL AND released_by_id IS NULL) OR (released_at IS NOT NULL AND released_by_id IS NOT NULL AND released_at >= created_at)",
        name: "order_shipping_holds_release_trace"
    end
  end
end
