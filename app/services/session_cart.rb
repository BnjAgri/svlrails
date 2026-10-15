class SessionCart
  Item = Struct.new(:product, :quantity) do
    def line_total_cents
      product.price_cents * quantity
    end
  end

  def initialize(session)
    @session = session
    @quantities = (session[:cart] || {}).dup
    @products = Product.purchasable.where(id: @quantities.keys).index_by { |product| product.id.to_s }
    @quantities.select! { |id, quantity| @products.key?(id) && quantity.is_a?(Integer) && quantity.positive? }
    session[:cart] = @quantities
  end

  def items
    @quantities.map { |id, quantity| Item.new(@products.fetch(id), quantity) }
  end

  def subtotal_cents
    items.sum(&:line_total_cents)
  end

  def add(product_id, quantity = 1)
    quantity = parse_quantity(quantity)
    raise ArgumentError, "Quantity must be at least 1." unless quantity.positive?

    product = Product.purchasable.find_by!(id: product_id)
    # A lost checkout response can leave the browser holding a consumed cart.
    # An explicit new add starts fresh rather than resubmitting that purchase.
    if @session[:checkout_cart_token].present? &&
        CheckoutAttempt.where(token: @session[:checkout_cart_token]).where.not(order_id: nil).exists?
      @quantities.clear
    end
    @session[:checkout_cart_token] = SecureRandom.hex(32) if @quantities.empty?
    total_quantity = @quantities.fetch(product.id.to_s, 0) + quantity
    raise ArgumentError, "Quantity is too large." if total_quantity > 2_147_483_647

    id = product.id.to_s
    @products[id] = product
    @quantities[id] = total_quantity
  end

  def update(product_id, quantity)
    quantity = parse_quantity(quantity)
    raise ArgumentError, "Quantity cannot be negative." if quantity.negative?
    return remove(product_id) if quantity.zero?

    id = product_id.to_s
    raise ActiveRecord::RecordNotFound unless @quantities.key?(id)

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
      raise ArgumentError, "Quantity must be a whole number."
    end
    raise ArgumentError, "Quantity is too large." if quantity > 2_147_483_647

    quantity
  end
end
