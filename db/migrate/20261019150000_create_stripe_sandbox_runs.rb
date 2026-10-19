class CreateStripeSandboxRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :stripe_sandbox_runs do |t|
      t.string :reference, null: false
      t.references :order, foreign_key: true, index: { unique: true }
      t.references :product, null: false, foreign_key: true
      t.references :promotion_code, null: false, foreign_key: true
      t.string :account_id, null: false
      t.string :key_fingerprint, null: false
      t.text :provenance, null: false
      t.datetime :operator_confirmed_at, null: false
      t.datetime :archived_at
      t.timestamps
    end
    add_index :stripe_sandbox_runs, :reference, unique: true
    add_check_constraint :stripe_sandbox_runs,
      "reference ~ '^SVL-SANDBOX-[a-f0-9]{32}$' AND account_id ~ '^acct_[A-Za-z0-9]+$' AND key_fingerprint ~ '^[a-f0-9]{64}$' AND length(provenance) > 0",
      name: "stripe_sandbox_runs_identity"

    create_table :stripe_sandbox_notifications do |t|
      t.references :stripe_sandbox_run, null: false, foreign_key: true
      t.string :notification, null: false
      t.string :identity, null: false
      t.timestamps
    end
    add_index :stripe_sandbox_notifications, [ :stripe_sandbox_run_id, :notification, :identity ], unique: true,
      name: "stripe_sandbox_notifications_once"
  end
end
