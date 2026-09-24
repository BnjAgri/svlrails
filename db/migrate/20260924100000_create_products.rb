class CreateProducts < ActiveRecord::Migration[8.1]
  def change
    create_table :products do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.integer :price_cents, null: false
      t.text :description
      t.string :image_url
      t.boolean :active, default: true, null: false

      t.timestamps
    end

    add_index :products, :slug, unique: true
    add_index :products, :active
  end
end
