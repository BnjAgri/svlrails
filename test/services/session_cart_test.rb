require "test_helper"

class SessionCartTest < ActiveSupport::TestCase
  test "session stores only product IDs and quantities and reloads current prices" do
    product = Product.create!(name: "Sample", slug: "sample", price_cents: 1200)
    session = {}
    cart = SessionCart.new(session)
    cart.add(product.id, 2)
    assert_equal({ product.id.to_s => 2 }, session[:cart])

    product.update!(price_cents: 1500)
    cart = SessionCart.new(session)
    assert_equal 3000, cart.subtotal_cents
    assert_equal({ product.id.to_s => 2 }, session[:cart])

    cart.update(product.id, 3)
    assert_equal({ product.id.to_s => 3 }, session[:cart])
    cart.remove(product.id)
    assert_empty session[:cart]
  end
end
