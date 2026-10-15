require "bigdecimal"

# Shared exact arithmetic for 21H quotations and the 21K simulation engine.
module CommercialMoney
  MAX_CENTS = 2_147_483_647

  def self.cents!(value)
    unless value.is_a?(Integer) && value.between?(0, MAX_CENTS)
      raise ArgumentError, "Montant hors des limites de stockage en centimes entiers."
    end
    value
  end

  def self.percentage!(value)
    unless value.is_a?(BigDecimal) || value.is_a?(String) && value.match?(/\A\d+(?:\.\d+)?\z/)
      raise ArgumentError, "Pourcentage décimal exact requis."
    end
    decimal = BigDecimal(value)
    raise ArgumentError, "Pourcentage hors limites." unless decimal.finite? && decimal > 0 && decimal <= 100

    decimal
  end

  def self.half_up(numerator, denominator)
    (2 * numerator + denominator) / (2 * denominator)
  end

  def self.discount_cents(subtotal_cents:, discount_percent: nil, fixed_amount_cents: nil)
    cents!(subtotal_cents)
    raise ArgumentError, "Une seule forme de remise requise." if discount_percent.nil? == fixed_amount_cents.nil?

    discount = if discount_percent
      fraction = percentage!(discount_percent).to_r / 100
      half_up(subtotal_cents * fraction.numerator, fraction.denominator)
    else
      cents!(fixed_amount_cents)
      raise ArgumentError, "Remise fixe strictement positive requise." unless fixed_amount_cents > 0
      fixed_amount_cents
    end
    [ discount, subtotal_cents ].min
  end

  def self.excluding_tax_cents(including_tax_cents, rate_bps)
    cents!(including_tax_cents)
    unless rate_bps.is_a?(Integer) && rate_bps.between?(0, 10_000)
      raise ArgumentError, "Taux fiscal entier requis, entre 0 et 10000 points de base."
    end
    half_up(including_tax_cents * 10_000, 10_000 + rate_bps)
  end
end
