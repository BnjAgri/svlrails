require "minitest/mock"

module StripeStub
  def with_stripe_sessions(sessions, payment_intents: nil)
    client = Struct.new(:v1).new(Struct.new(:checkout, :payment_intents).new(Struct.new(:sessions).new(sessions), payment_intents))
    Stripe::StripeClient.stub(:new, client) { yield }
  end

  def stripe_session(id: "cs_test_order", status: "open", payment_status: "unpaid", payment_intent: nil)
    Stripe::StripeObject.construct_from(id: id, status: status, payment_status: payment_status,
      payment_intent: payment_intent, url: "https://checkout.stripe.com/c/pay/#{id}")
  end
end
