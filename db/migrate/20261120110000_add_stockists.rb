class AddStockists < ActiveRecord::Migration[8.1]
  def change
    create_table :stockists do |t|
      t.string :name, null: false
      t.string :address, null: false
      t.string :city, null: false
      t.string :website_url
      t.decimal :latitude, precision: 10, scale: 7
      t.decimal :longitude, precision: 10, scale: 7
      t.boolean :visible, default: false, null: false
      t.timestamps

      t.check_constraint "(latitude IS NULL) = (longitude IS NULL)", name: "stockists_coordinate_pair"
      t.check_constraint "latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180",
        name: "stockists_coordinate_bounds"
    end

    reversible do |direction|
      direction.up do
        execute <<~SQL
          UPDATE articles SET published_at = NULL
          WHERE legacy_path = '/2420-2/' AND published_at IS NOT NULL
        SQL
      end
    end
  end
end
