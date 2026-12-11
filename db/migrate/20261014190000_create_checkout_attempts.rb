class CreateCheckoutAttempts < ActiveRecord::Migration[8.1]
  def change
    create_table :checkout_attempts do |t|
      t.string :token, null: false
      t.string :session_digest, null: false
      t.references :order, foreign_key: true, index: { unique: true }
      t.timestamps
    end
    add_index :checkout_attempts, :token, unique: true
  end
end
