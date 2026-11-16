class AddContractTermsAndWithdrawalRequests < ActiveRecord::Migration[8.1]
  def change
    add_column :orders, :terms_version, :string
    add_column :orders, :terms_accepted_at, :datetime
    add_column :orders, :terms_text, :text
    add_column :orders, :delivery_commitment, :string

    create_table :withdrawal_requests do |t|
      t.string :submission_key, null: false
      t.string :name, null: false
      t.string :email, null: false
      t.text :purchase_details, null: false
      t.datetime :submitted_at, null: false
      t.datetime :notified_at
      t.timestamps
    end
    add_index :withdrawal_requests, :submission_key, unique: true
  end
end
