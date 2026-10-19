class CheckoutOrder
  class InvalidCart < StandardError; end

  def initialize(order:, cart:, attempt:, session_digest:)
    @order = order
    @cart = cart
    @attempt = attempt
    @session_digest = session_digest
  end

  def call
    CommercialCheckoutAccess.historical!(@order)
    @created = false
    @attempt.with_lock do
      @attempt.verify_session!(@session_digest)
      if @attempt.order
        CommercialCheckoutAccess.historical!(@attempt.order)
        unless @attempt.order.user_id == @order.user_id
          raise CheckoutAttempt::Invalid, "Invalid checkout attempt."
        end
        @attempt.order
      else
        create_order!
      end
    end
  rescue CommercialCheckoutAccess::Closed => error
    raise InvalidCart, error.message
  end

  def created?
    @created
  end

  private

  def create_order!
    raise InvalidCart, "This order has already been created." unless @order.new_record?
    validate_cart!
    products = Product.where(id: @cart.keys).order(:id).lock.index_by { |product| product.id.to_s }
    unless products.size == @cart.size && products.values.all?(&:purchasable?)
      raise InvalidCart, "Un produit est indisponible. Veuillez modifier votre panier avant de valider la commande."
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
    @attempt.update!(order: @order)
    OrderMailer.order_created(@order).deliver_later
    OrderMailer.new_order(@order).deliver_later
    @created = true
    @order
  end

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
