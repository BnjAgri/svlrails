require "test_helper"
require "minitest/mock"

class CheckoutTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  test "historical purchase routes are absent even with a purchasable cart" do
    product = Product.create!(name: "Sample", slug: "sample", price_cents: 1200)
    post cart_items_path, params: { product_id: product.id, quantity: 2 }
    original_cart = session[:cart].dup
    routes = [ [ :get, "/checkout/new" ], [ :post, "/checkout" ], [ :post, "/commande/confirm" ],
      [ :post, "/orders/#{orders(:guest).id}/payment" ] ]

    Stripe::StripeClient.stub(:new, ->(*) { flunk "Removed purchases must never reach Stripe" }) do
      assert_no_enqueued_jobs do
        assert_no_difference [ "Order.count", "OrderItem.count", "CheckoutAttempt.count", "StripeCheckoutAttempt.count" ] do
          routes.each do |method, path|
            assert_raises(ActionController::RoutingError) do
              Rails.application.routes.recognize_path(path, method: method)
            end
            public_send(method, path)
            assert_response :not_found
          end
        end
      end
    end
    get cart_path
    assert_response :success
    assert_equal original_cart, session[:cart]
    assert_select "button[disabled]", "Commander"
    assert_select "a[href^='/checkout'], form[action^='/checkout'], form[action$='/payment']", count: 0
  end

  test "all commercial checkout entry points remain closed without provider calls or writes" do
    Stripe::StripeClient.stub(:new, ->(*) { flunk "Closed checkout must not reach Stripe" }) do
      assert_no_enqueued_jobs do
        assert_no_difference [ "Order.count", "OrderItem.count", "CheckoutAttempt.count", "StripeCheckoutAttempt.count" ] do
          get "/commande"
          assert_response :forbidden
          get "/commande/status"
          assert_response :not_found
          [ "/commande", "/commande/search", "/commande/quote",
            "/commande/prepare_payment", "/commande/payment", "/commande/cancel" ].each do |path|
            post path
            assert_response :forbidden
          end
        end
      end
    end
  end
end
