module CartsHelper
  def cart_price(cents)
    number_with_precision(cents.to_d / 100, precision: 2)
  end
end
