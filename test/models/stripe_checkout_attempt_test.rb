require "test_helper"
require_relative "../support/stripe_checkout_preparation_helpers"

class StripeCheckoutAttemptTest < ActiveSupport::TestCase
  include StripeCheckoutPreparationHelpers

  setup do
    @order = commercial_order
    @attempt = StripeCheckoutAttempt.create!(StripeCheckoutRequest.build(order: @order, generation: 1, settings: stripe_settings)
      .merge(order: @order, generation: 1, idempotency_key: "model-#{@order.id}"))
  end

  test "request identity snapshots versions and history remain immutable" do
    [ :request_payload, :request_digest, :api_version, :builder_version, :generation, :idempotency_key,
      :configuration_snapshot, :quote_digest, :total_cents ].each do |field|
      assert_raises(ActiveRecord::ReadonlyAttributeError) { @attempt.update!(field => nil) }
    end
    assert_not @attempt.destroy
    assert_raises(ActiveRecord::DeleteRestrictionError) { @order.destroy! }
    now = Time.current
    @attempt.update!(status: :open, stripe_session_id: "cs_model", first_sent_at: now, last_sent_at: now, session_recorded_at: now)
    assert_not @attempt.update(stripe_session_id: "cs_replacement")
    @attempt.reload
    assert_not @attempt.update(first_sent_at: 24.hours.ago)
  end

  test "SQL protects active generation identity state digests amount and foreign key ownership" do
    duplicate = @attempt.dup
    assert_raises ActiveRecord::RecordNotUnique do
      StripeCheckoutAttempt.transaction(requires_new: true) { duplicate.save!(validate: false) }
    end
    other_order = commercial_order
    other = StripeCheckoutAttempt.create!(StripeCheckoutRequest.build(order: other_order, generation: 1, settings: stripe_settings)
      .merge(order: other_order, generation: 1, idempotency_key: "model-#{other_order.id}"))
    [ { generation: 0 }, { generation: 2 }, { status: "unknown" }, { status: "open" },
      { status: "nonpayable" }, { status: "review", reviewed_at: Time.current }, { total_cents: 0 },
      { currency: "USD" }, { request_digest: "invalid" }, { request_payload: {} }, { configuration_snapshot: [] },
      { idempotency_key: "" }, { last_sent_at: Time.current }, { order_id: -1 },
      { generation: 2, previous_attempt_id: other.id } ].each do |attributes|
      assert_raises(ActiveRecord::StatementInvalid, attributes.inspect) do
        StripeCheckoutAttempt.transaction(requires_new: true) { StripeCheckoutAttempt.where(id: @attempt.id).update_all(attributes) }
      end
    end
    now = Time.current
    @attempt.update!(status: :open, stripe_session_id: "cs_unique", first_sent_at: now, last_sent_at: now, session_recorded_at: now)
    assert_raises ActiveRecord::RecordNotUnique do
      StripeCheckoutAttempt.transaction(requires_new: true) do
        StripeCheckoutAttempt.where(id: other.id).update_all(status: "open", stripe_session_id: "cs_unique",
          first_sent_at: now, last_sent_at: now, session_recorded_at: now)
      end
    end
    assert_raises ActiveRecord::RecordNotUnique do
      StripeCheckoutAttempt.transaction(requires_new: true) do
        StripeCheckoutAttempt.where(id: other.id).update_all(idempotency_key: @attempt.idempotency_key)
      end
    end
  end

  test "a SQL client cannot insert a second potentially payable generation" do
    next_attempt = StripeCheckoutAttempt.new(StripeCheckoutRequest.successor(@attempt).merge(
      order: @order, previous_attempt: @attempt, generation: 2, idempotency_key: "model-next-#{@order.id}"))
    assert_raises ActiveRecord::RecordNotUnique do
      StripeCheckoutAttempt.transaction(requires_new: true) { next_attempt.save!(validate: false) }
    end
  end
end
