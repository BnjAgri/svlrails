class AddWordpressMetadataToArticles < ActiveRecord::Migration[8.1]
  def change
    add_column :articles, :legacy_path, :string
    add_index :articles, :legacy_path, unique: true
    add_column :articles, :wordpress_published_at, :datetime
    add_column :articles, :html_content, :boolean, default: false, null: false
  end
end
