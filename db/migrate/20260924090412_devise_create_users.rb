# frozen_string_literal: true

class DeviseCreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :email, null: false, default: ""
      t.string :encrypted_password, null: false, default: ""
      t.datetime :remember_created_at

      t.string :first_name
      t.string :last_name
      t.string :address
      t.string :postcode
      t.string :city
      t.boolean :admin, null: false, default: false

      t.timestamps null: false
    end

    add_index :users, "lower(email)", unique: true, name: "index_users_on_lower_email"
  end
end
