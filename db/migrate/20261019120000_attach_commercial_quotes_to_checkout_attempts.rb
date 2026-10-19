class AttachCommercialQuotesToCheckoutAttempts < ActiveRecord::Migration[8.1]
  def change
    add_column :stripe_payment_incidents, :reason, :string
    add_column :checkout_attempts, :commercial_quote_snapshot, :jsonb
    add_column :checkout_attempts, :commercial_quoted_at, :datetime
    add_check_constraint :checkout_attempts, <<~SQL.squish, name: "checkout_attempts_commercial_quote"
      (commercial_quote_snapshot IS NULL AND commercial_quoted_at IS NULL) OR
      (commercial_quote_snapshot IS NOT NULL AND commercial_quoted_at IS NOT NULL AND
       jsonb_typeof(commercial_quote_snapshot) = 'object' AND commercial_quote_snapshot <> '{}'::jsonb)
    SQL
  end
end
