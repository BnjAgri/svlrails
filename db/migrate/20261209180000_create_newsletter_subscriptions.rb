class CreateNewsletterSubscriptions < ActiveRecord::Migration[8.1]
  def change
    create_table :newsletter_subscriptions do |t|
      t.string :email, null: false, limit: 254
      t.integer :status, null: false, default: 0
      t.datetime :consented_at, null: false
      t.string :consent_text, null: false
      t.string :consent_source, null: false
      t.datetime :withdrawn_at
      t.timestamps
    end

    add_index :newsletter_subscriptions, :email, unique: true
    add_check_constraint :newsletter_subscriptions,
      "(status = 0 AND withdrawn_at IS NULL) OR (status = 1 AND withdrawn_at IS NOT NULL)",
      name: "newsletter_status_matches_withdrawal"
  end
end
