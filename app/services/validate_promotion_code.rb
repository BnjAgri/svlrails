require "uri"

# Read-only quotation. It neither reserves nor confirms a use and is not an authorization to charge.
class ValidatePromotionCode
  Result = Data.define(:promotion_code_id, :subtotal_cents, :discount_cents, :discounted_subtotal_cents,
    :snapshot, :error_code, :message) do
    def success?
      error_code.nil?
    end
  end

  def initialize(code:, items:, customer_email: nil, at: Time.current)
    @code = code.to_s.strip.upcase
    @items = items
    @customer_email = customer_email.to_s.strip.downcase
    @at = at
  end

  def call
    @subtotal = nil
    promotion = PromotionCode.find_by(code: @code)
    return failure(:unknown_code, "Ce code promotionnel est inconnu.") unless promotion
    return failure(:inactive_code, "Ce code promotionnel est désactivé.") unless promotion.active?
    return failure(:not_started, "Ce code promotionnel n’est pas encore valide.") if promotion.starts_at && @at < promotion.starts_at
    return failure(:expired, "Ce code promotionnel a expiré.") if promotion.ends_at && @at >= promotion.ends_at
    return failure(:invalid_cart, "Le panier doit contenir des quantités entières valides.") unless valid_items?

    products = Product.purchasable.where(id: @items.keys).index_by { |product| product.id.to_s }
    unless products.size == @items.size
      return failure(:unavailable_products, "Un produit est indisponible. Veuillez modifier le panier.")
    end
    @subtotal = @items.sum do |id, quantity|
      product = products.fetch(id.to_s)
      product.price_cents * quantity - product.quantity_discount_cents(quantity)
    end
    unless @subtotal.between?(0, 2_147_483_647)
      return failure(:invalid_cart, "Le montant du panier dépasse les limites autorisées.")
    end
    if promotion.minimum_subtotal_cents && @subtotal < promotion.minimum_subtotal_cents
      return failure(:insufficient_subtotal, "Le montant des produits est insuffisant pour ce code.")
    end
    if promotion.max_uses && promotion.redemptions.count >= promotion.max_uses
      return failure(:quota_reached, "Le nombre maximal d’utilisations de ce code est atteint.")
    end
    if promotion.once_per_customer?
      unless @customer_email.match?(URI::MailTo::EMAIL_REGEXP)
        return failure(:customer_required, "Une adresse email valide est nécessaire pour ce code.")
      end
      if promotion.redemptions.exists?(customer_email: @customer_email)
        return failure(:already_used, "Ce code a déjà été utilisé pour cette adresse email.")
      end
    end

    discount = CommercialMoney.discount_cents(subtotal_cents: @subtotal,
      discount_percent: promotion.discount_percent, fixed_amount_cents: promotion.fixed_amount_cents)
    Result.new(promotion_code_id: promotion.id, subtotal_cents: @subtotal, discount_cents: discount,
      discounted_subtotal_cents: @subtotal - discount, snapshot: promotion.commercial_snapshot,
      error_code: nil, message: "Code promotionnel valide.")
  end

  private

  def valid_items?
    @items.is_a?(Hash) && @items.any? && @items.keys.map(&:to_s).uniq.size == @items.size &&
      @items.all? { |id, quantity| id.to_s.match?(/\A[1-9][0-9]*\z/) &&
        quantity.is_a?(Integer) && quantity.between?(1, 2_147_483_647) }
  end

  def failure(code, message)
    Result.new(promotion_code_id: nil, subtotal_cents: @subtotal, discount_cents: 0,
      discounted_subtotal_cents: @subtotal, snapshot: nil, error_code: code, message: message)
  end
end
