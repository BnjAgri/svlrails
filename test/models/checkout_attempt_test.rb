require "test_helper"

class CheckoutAttemptTest < ActiveSupport::TestCase
  SessionSnapshot = Class.new(Hash) do
    attr_accessor :id
  end

  test "an empty cart without an attempt raises the shared error without creating a row" do
    browser = SessionSnapshot.new
    browser.id = Rack::Session::SessionId.new(SecureRandom.hex(16))
    assert_no_difference "CheckoutAttempt.count" do
      error = assert_raises(CheckoutAttempt::Invalid) { CheckoutAttempt.for_session(browser) }
      assert_equal "Your cart is empty.", error.message
    end
  end

  test "legacy cart snapshots resolve to the same attempt before either response is saved" do
    first = SessionSnapshot.new
    first[:cart] = { "1" => 2 }
    first.id = Rack::Session::SessionId.new(SecureRandom.hex(16))
    second = first.dup
    one = CheckoutAttempt.for_session(first, submitted_token: SecureRandom.hex(32))
    two = CheckoutAttempt.for_session(second, submitted_token: SecureRandom.hex(32))
    assert_equal one.id, two.id
    assert_equal first[:checkout_cart_token], second[:checkout_cart_token]
  end

  test "another session cannot claim a known token" do
    owner = SessionSnapshot.new
    owner[:cart] = { "1" => 1 }
    owner.id = Rack::Session::SessionId.new(SecureRandom.hex(16))
    attempt = CheckoutAttempt.for_session(owner)
    stranger = owner.dup
    stranger.delete(:checkout_owner_token)
    stranger.id = Rack::Session::SessionId.new(SecureRandom.hex(16))
    assert_raises(CheckoutAttempt::Invalid) { CheckoutAttempt.for_session(stranger, submitted_token: attempt.token) }
  end

  test "database rejects duplicate tokens and duplicate order associations" do
    original = CheckoutAttempt.create!(token: SecureRandom.hex(32), session_digest: "test-session", order: orders(:guest))
    [ { token: original.token, session_digest: "other-session" },
      { token: SecureRandom.hex(32), session_digest: "test-session", order_id: original.order_id } ].each do |attributes|
      assert_raises(ActiveRecord::RecordNotUnique) do
        CheckoutAttempt.transaction(requires_new: true) do
          CheckoutAttempt.insert_all!([ attributes ])
        end
      end
    end
  end

  test "an order linked to an attempt cannot be deleted and recreated by replay" do
    order = orders(:guest)
    CheckoutAttempt.create!(token: SecureRandom.hex(32), session_digest: "test-session", order: order)
    assert_raises(ActiveRecord::DeleteRestrictionError) { order.destroy! }
    assert Order.exists?(order.id)
  end
end
