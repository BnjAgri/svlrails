class AddTemporaryUnavailabilityToProducts < ActiveRecord::Migration[8.1]
  def change
    add_column :products, :temporarily_unavailable, :boolean, default: false, null: false
  end
end
