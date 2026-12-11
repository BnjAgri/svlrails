class UpdatePaillettesSachetCopy < ActiveRecord::Migration[8.1]
  PREVIOUS_DESCRIPTION = "Spiruline en paillettes séchée à basse température, en sachet de 100 g."
  PREVIOUS_INGREDIENTS = "100 % spiruline."
  DESCRIPTION = <<~TEXT.chomp
    Je cultive, récolte et sèche cette spiruline à ma ferme, au pied du Ventoux. Produite en petites quantités et séchée à basse température, elle se présente en fines paillettes faciles à incorporer à votre alimentation.

    Le sachet de 100 g est idéal pour découvrir ma spiruline ou pour une cure ponctuelle de 3 semaines à 1 mois.
  TEXT
  INGREDIENTS = "100 % spiruline, sans autre ingrédient."

  def up
    replace_copy(PREVIOUS_DESCRIPTION, PREVIOUS_INGREDIENTS, DESCRIPTION, INGREDIENTS)
  end

  def down
    replace_copy(DESCRIPTION, INGREDIENTS, PREVIOUS_DESCRIPTION, PREVIOUS_INGREDIENTS)
  end

  private

  def replace_copy(old_description, old_ingredients, description, ingredients)
    execute <<~SQL
      UPDATE products
      SET description = #{connection.quote(description)}, ingredients = #{connection.quote(ingredients)}
      WHERE sku = 'SVL-PAIL-S100'
        AND description = #{connection.quote(old_description)}
        AND ingredients = #{connection.quote(old_ingredients)}
    SQL
  end
end
