class SessionCart
  MAX_QUANTITY = 2_147_483_647

  Item = Struct.new(:product, :quantity, :product_id) do
    def available?
      product&.purchasable? || false
    end

    def line_total_cents
      product.price_cents * quantity - quantity_discount_cents if product
    end

    def quantity_discount_cents
      product ? product.quantity_discount_cents(quantity) : 0
    end

    def paillettes_loyalty_lot?
      Product.paillettes_loyalty_lot?(sku: product&.sku, quantity: quantity)
    end
  end

  def self.quantities(session)
    (session[:cart] || {}).select do |id, quantity|
      id.is_a?(String) && id.match?(/\A[1-9]\d*\z/) && quantity.is_a?(Integer) && quantity.between?(1, MAX_QUANTITY)
    end
  end

  def initialize(session)
    @session = session
    @quantities = self.class.quantities(session)
    @products = Product.where(id: @quantities.keys).index_by { |product| product.id.to_s }
    session[:cart] = @quantities
  end

  def items
    @quantities.map { |id, quantity| Item.new(@products[id], quantity, id) }
  end

  def subtotal_cents
    items.sum(&:line_total_cents) if items.all?(&:product)
  end

  def paillettes_loyalty_order?
    entries = items
    entries.one? && entries.first.available? && entries.first.paillettes_loyalty_lot?
  end

  def add(product_id, quantity = 1, up_to_limit: false)
    quantity = parse_quantity(quantity)
    raise ArgumentError, "La quantité doit être au moins égale à 1." unless quantity.positive?

    product = Product.purchasable.find_by!(id: product_id)
    # A lost checkout response can leave the browser holding a consumed cart.
    # An explicit new add starts fresh rather than resubmitting that purchase.
    if @session[:checkout_cart_token].present? &&
        CheckoutAttempt.where(token: @session[:checkout_cart_token]).where.not(order_id: nil).exists?
      @quantities.clear
    end
    id = product.id.to_s
    current_quantity = @quantities.fetch(id, 0)
    remaining = MAX_QUANTITY - current_quantity
    quantity = [ quantity, remaining ].min if up_to_limit
    return 0 if quantity.zero?

    raise ArgumentError, "La quantité demandée est trop élevée." if quantity > remaining

    @session[:checkout_cart_token] = SecureRandom.hex(32) if @quantities.empty?
    @products[id] = product
    @quantities[id] = current_quantity + quantity
    up_to_limit ? quantity : @quantities[id]
  end

  def update(product_id, quantity)
    quantity = parse_quantity(quantity)
    raise ArgumentError, "La quantité ne peut pas être négative." if quantity.negative?
    return remove(product_id) if quantity.zero?

    id = product_id.to_s
    raise ActiveRecord::RecordNotFound unless @quantities.key?(id) && @products[id]&.purchasable?

    @quantities[id] = quantity
  end

  def remove(product_id)
    @quantities.delete(product_id.to_s)
  end

  def clear
    @quantities.clear
  end

  private

  def parse_quantity(value)
    quantity = begin
      Integer(value.to_s, 10)
    rescue ArgumentError
      raise ArgumentError, "La quantité doit être un nombre entier."
    end
    raise ArgumentError, "La quantité demandée est trop élevée." if quantity > MAX_QUANTITY

    quantity
  end
end
