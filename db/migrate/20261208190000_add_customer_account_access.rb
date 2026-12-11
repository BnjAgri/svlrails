class AddCustomerAccountAccess < ActiveRecord::Migration[8.1]
  def change
    change_table :users do |table|
      table.string :confirmation_token
      table.datetime :confirmed_at
      table.datetime :confirmation_sent_at
      table.string :unconfirmed_email
      table.string :reset_password_token
      table.datetime :reset_password_sent_at
    end
    add_index :users, :confirmation_token, unique: true
    add_index :users, :reset_password_token, unique: true

    add_column :checkout_attempts, :customer_draft, :jsonb
    add_column :checkout_attempts, :customer_draft_expires_at, :datetime
    add_index :checkout_attempts, :customer_draft_expires_at, where: "customer_draft_expires_at IS NOT NULL"
  end
end
