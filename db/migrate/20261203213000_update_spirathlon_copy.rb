class UpdateSpirathlonCopy < ActiveRecord::Migration[8.1]
  def up
    description = <<~TEXT.chomp
      Avec Spirathlon®, j'ai associé ma spiruline, cultivée et récoltée à Pernes-les-Fontaines, à de l'acérola, un petit fruit extrêmement riche en vitamine C.

      Naturellement, la spiruline contient pratiquement tout, sauf le gras, le sucre... et la vitamine C. Or cette vitamine C est importante pour fixer le fer que vous apporte la spiruline.

      Cette association, pensée pour les sportifs et les personnes qui ont besoin d'un coup de fouet est non seulement pleine de sens d'un point de vue nutritionnel, mais aussi très agréable avec son petit goût acidulé.
    TEXT

    execute <<~SQL
      UPDATE products
      SET description = #{connection.quote(description)},
          ingredients = '100 g de spiruline et 10 g d''acérola. Sans autre ingrédient.'
      WHERE sku = 'SVL-SPIRATHLON-110'
    SQL
  end
end
