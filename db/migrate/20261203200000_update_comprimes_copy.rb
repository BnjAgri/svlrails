class UpdateComprimesCopy < ActiveRecord::Migration[8.1]
  def up
    description = <<~TEXT.chomp
      Je cultive et récolte cette spiruline à ma ferme, à Pernes-les-Fontaines, au pied du Ventoux. Après un séchage à basse température, elle est proposée en comprimés pour faciliter sa consommation au quotidien.

      Pas de préparation, pas besoin de la mélanger à un aliment : les comprimés se prennent simplement avec un verre d'eau, à la maison comme en déplacement.
    TEXT

    execute <<~SQL
      UPDATE products
      SET description = #{connection.quote(description)},
          ingredients = '100 % spiruline, sans autre ingrédient.'
      WHERE sku = 'SVL-COMP-100'
    SQL
  end
end
