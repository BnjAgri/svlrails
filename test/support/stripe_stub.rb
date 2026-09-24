require "minitest/mock"

module StripeStub
  def with_stripe_sessions(sessions)
    client = Struct.new(:v1).new(Struct.new(:checkout).new(Struct.new(:sessions).new(sessions)))
    Stripe::StripeClient.stub(:new, client) { yield }
  end

  def stripe_session(id: "cs_test_order", status: "open")
    Stripe::StripeObject.construct_from(id: id, status: status, url: "https://checkout.stripe.com/c/pay/#{id}")
  end
end
