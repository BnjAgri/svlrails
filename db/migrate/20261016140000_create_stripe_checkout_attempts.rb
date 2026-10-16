class CreateStripeCheckoutAttempts < ActiveRecord::Migration[8.1]
  def change
    create_table :stripe_checkout_attempts do |t|
      t.references :order, null: false, foreign_key: true
      t.bigint :previous_attempt_id
      t.integer :generation, null: false
      t.string :idempotency_key, null: false
      t.jsonb :request_payload, null: false
      t.string :request_digest, null: false
      t.string :quote_digest, null: false
      t.string :builder_version, null: false
      t.string :api_version, null: false
      t.jsonb :configuration_snapshot, null: false
      t.integer :total_cents, null: false
      t.string :currency, null: false
      t.string :stripe_session_id
      t.string :status, null: false, default: "prepared"
      t.datetime :first_sent_at
      t.datetime :last_sent_at
      t.datetime :session_recorded_at
      t.datetime :verified_at
      t.datetime :nonpayable_at
      t.datetime :reviewed_at
      t.string :last_error_code
      t.jsonb :nonpayment_proof
      t.timestamps
    end
    add_index :stripe_checkout_attempts, [ :order_id, :generation ], unique: true
    add_index :stripe_checkout_attempts, [ :id, :order_id ], unique: true
    add_index :stripe_checkout_attempts, :previous_attempt_id, unique: true
    add_foreign_key :stripe_checkout_attempts, :stripe_checkout_attempts,
      column: [ :previous_attempt_id, :order_id ], primary_key: [ :id, :order_id ]
    add_index :stripe_checkout_attempts, :idempotency_key, unique: true
    add_index :stripe_checkout_attempts, :stripe_session_id, unique: true
    add_index :stripe_checkout_attempts, :order_id, unique: true,
      where: "status <> 'nonpayable'", name: "index_stripe_checkout_attempts_one_potential_payment"
    add_check_constraint :stripe_checkout_attempts,
      "(generation = 1 AND previous_attempt_id IS NULL) OR (generation > 1 AND previous_attempt_id IS NOT NULL AND previous_attempt_id <> id)",
      name: "stripe_checkout_attempts_generation"
    add_check_constraint :stripe_checkout_attempts,
      "total_cents > 0 AND currency = 'EUR'", name: "stripe_checkout_attempts_money"
    add_check_constraint :stripe_checkout_attempts,
      "request_digest ~ '^[a-f0-9]{64}$' AND quote_digest ~ '^[a-f0-9]{64}$'", name: "stripe_checkout_attempts_digests"
    add_check_constraint :stripe_checkout_attempts,
      "jsonb_typeof(request_payload) = 'object' AND request_payload <> '{}'::jsonb AND " \
      "jsonb_typeof(configuration_snapshot) = 'object' AND configuration_snapshot <> '{}'::jsonb",
      name: "stripe_checkout_attempts_objects"
    add_check_constraint :stripe_checkout_attempts,
      "btrim(idempotency_key) <> '' AND btrim(builder_version) <> '' AND btrim(api_version) <> '' AND " \
      "(stripe_session_id IS NULL OR btrim(stripe_session_id) <> '')", name: "stripe_checkout_attempts_references"
    add_check_constraint :stripe_checkout_attempts, <<~SQL.squish, name: "stripe_checkout_attempts_state"
      (status = 'prepared' AND first_sent_at IS NULL AND stripe_session_id IS NULL) OR
      (status = 'creating' AND first_sent_at IS NOT NULL AND stripe_session_id IS NULL) OR
      (status IN ('open', 'completed') AND first_sent_at IS NOT NULL AND stripe_session_id IS NOT NULL AND session_recorded_at IS NOT NULL) OR
      (status = 'nonpayable' AND first_sent_at IS NOT NULL AND stripe_session_id IS NOT NULL AND nonpayable_at IS NOT NULL
        AND nonpayment_proof IS NOT NULL AND jsonb_typeof(nonpayment_proof) = 'object' AND nonpayment_proof <> '{}'::jsonb) OR
      (status = 'review' AND reviewed_at IS NOT NULL AND last_error_code IS NOT NULL)
    SQL
    add_check_constraint :stripe_checkout_attempts, <<~SQL.squish, name: "stripe_checkout_attempts_dates"
      (first_sent_at IS NULL) = (last_sent_at IS NULL) AND
      (first_sent_at IS NULL OR last_sent_at >= first_sent_at) AND
      (session_recorded_at IS NULL OR session_recorded_at >= first_sent_at) AND
      (nonpayable_at IS NULL OR nonpayable_at >= first_sent_at)
    SQL
  end
end
