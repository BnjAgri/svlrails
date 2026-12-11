class AddCommercialDetailsToProducts < ActiveRecord::Migration[8.1]
  def change
    add_column :products, :sku, :string
    add_index :products, :sku, unique: true
    add_column :products, :short_description, :text
    add_column :products, :net_weight_grams, :integer
    add_column :products, :shipping_weight_grams, :integer
    add_column :products, :packaging_type, :string
    add_column :products, :ingredients, :text
    add_column :products, :storage_instructions, :text
    add_column :products, :image_alt, :string
  end
end
