class CheckoutOrder
  class InvalidCart < StandardError; end

  def initialize(order:, cart:)
    @order = order
    @cart = cart
  end

  def call
    raise InvalidCart, "This order has already been created." unless @order.new_record?

    Order.transaction do
      validate_cart!
      products = Product.where(id: @cart.keys).order(:id).lock.index_by { |product| product.id.to_s }
      unless products.size == @cart.size && products.values.all?(&:active?)
        raise InvalidCart, "A product is no longer available. Please review your cart."
      end

      @order.status = :pending
      @order.subtotal_cents = @cart.sum { |id, quantity| products.fetch(id).price_cents * quantity }
      # Monetary columns are signed 32-bit integers. Reject overflow as a cart error.
      if @order.subtotal_cents > 2_147_483_647
        raise InvalidCart, "Your cart total is too large. Please reduce the quantities."
      end
      @order.discount_cents = 0
      @order.shipping_cents = 0
      @order.total_cents = @order.subtotal_cents - @order.discount_cents + @order.shipping_cents
      @order.save!

      @cart.each do |id, quantity|
        product = products.fetch(id)
        @order.order_items.create!(product: product, quantity: quantity, unit_price_cents: product.price_cents)
      end
      OrderMailer.order_created(@order).deliver_later
      OrderMailer.new_order(@order).deliver_later
    end
    @order
  end

  private

  def validate_cart!
    raise InvalidCart, "Your cart is empty." if @cart.blank?

    unless @cart.is_a?(Hash) && @cart.all? { |id, quantity|
      id.is_a?(String) && id.match?(/\A[1-9][0-9]*\z/) &&
        quantity.is_a?(Integer) && quantity.between?(1, 2_147_483_647)
    }
      raise InvalidCart, "Your cart contains an invalid quantity or product. Please review your cart."
    end
  end
end
