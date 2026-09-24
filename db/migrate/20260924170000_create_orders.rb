class CreateOrders < ActiveRecord::Migration[8.1]
  def change
    create_table :orders do |t|
      t.references :user, null: true, foreign_key: true
      t.integer :status, default: 0, null: false
      t.string :customer_email
      t.string :shipping_first_name
      t.string :shipping_last_name
      t.string :shipping_address
      t.string :shipping_postcode
      t.string :shipping_city
      t.integer :subtotal_cents, default: 0, null: false
      t.integer :discount_cents, default: 0, null: false
      t.integer :shipping_cents, default: 0, null: false
      t.integer :total_cents, default: 0, null: false
      t.string :stripe_checkout_session_id
      t.string :stripe_payment_intent_id
      t.datetime :paid_at
      t.datetime :sent_at
      t.datetime :completed_at

      t.timestamps
    end

    add_index :orders, :status
    add_index :orders, :stripe_checkout_session_id
    add_index :orders, :stripe_payment_intent_id
  end
end
