class UpdatePaillettesPotCopy < ActiveRecord::Migration[8.1]
  PREVIOUS_DESCRIPTION = "Spiruline en paillettes, en pot rigide en PEHD alimentaire contenant 250 g nets."
  PREVIOUS_INGREDIENTS = "Spiruline en paillettes."
  DESCRIPTION = <<~TEXT.chomp
    Je cultive, récolte et sèche cette spiruline à Pernes-les-Fontaines, au pied du Ventoux. Produite en petites quantités et séchée à basse température, elle se présente en fines paillettes faciles à incorporer à votre alimentation.

    Le pot de 250 g, c'est la grande cure : 2 à 3 mois de spiruline pour celles et ceux qui souhaitent en consommer régulièrement.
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
      WHERE sku = 'SVL-PAIL-P250'
        AND description = #{connection.quote(old_description)}
        AND ingredients = #{connection.quote(old_ingredients)}
    SQL
  end
end
