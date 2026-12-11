class TimestampUncertainCheckoutCreation < ActiveRecord::Migration[8.1]
  def change
    add_column :orders, :stripe_checkout_creation_started_at, :datetime
  end
end
