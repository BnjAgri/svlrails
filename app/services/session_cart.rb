class SessionCart
  Item = Struct.new(:product, :quantity) do
    def line_total_cents
      product.price_cents * quantity
    end
  end

  def initialize(session)
    @session = session
    @quantities = (session[:cart] || {}).dup
    @products = Product.where(id: @quantities.keys, active: true).index_by { |product| product.id.to_s }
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

    product = Product.find_by!(id: product_id, active: true)
    # A lost checkout response can leave the browser holding a consumed cart.
    # An explicit new add starts fresh rather than resubmitting that purchase.
    if @session[:checkout_cart_token].present? &&
        CheckoutAttempt.where(token: @session[:checkout_cart_token]).where.not(order_id: nil).exists?
      @quantities.clear
    end
    @session[:checkout_cart_token] = SecureRandom.hex(32) if @quantities.empty?
    id = product.id.to_s
    @products[id] = product
    @quantities[id] = @quantities.fetch(id, 0) + quantity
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
    Integer(value.to_s, 10)
  rescue ArgumentError
    raise ArgumentError, "Quantity must be a whole number."
  end
end
