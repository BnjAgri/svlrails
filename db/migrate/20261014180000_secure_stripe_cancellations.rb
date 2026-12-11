class SecureStripeCancellations < ActiveRecord::Migration[8.1]
  def change
    add_column :orders, :stripe_checkout_creation_pending, :boolean, default: false, null: false

    create_table :stripe_payment_incidents do |t|
      t.references :order, null: false, foreign_key: true
      t.string :stripe_event_id, null: false
      t.string :event_type, null: false
      t.string :checkout_session_id, null: false
      t.string :payment_intent_id
      t.integer :amount_cents, null: false
      t.string :currency, null: false
      t.datetime :resolved_at
      t.timestamps
    end
    add_index :stripe_payment_incidents, :stripe_event_id, unique: true
    add_index :stripe_payment_incidents, [ :order_id, :checkout_session_id ]
  end
end
