require "test_helper"
require_relative "../support/stripe_stub"

class AdminOrderTransitionsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActionMailer::TestHelper
  include StripeStub

  setup do
    @order = orders(:guest)
    @transitions = [
      { action: :cancel, from: "pending", to: "cancelled", mail: :order_cancelled },
      { action: :mark_sent, from: "paid", to: "sent", mail: :order_sent, timestamp: :sent_at },
      { action: :mark_done, from: "sent", to: "done", mail: :order_done, timestamp: :completed_at }
    ]
  end

  test "admin transitions set status and timestamps and enqueue exactly one correct mail job" do
    sign_in users(:admin)
    @transitions.each do |transition|
      @order.update!(status: transition[:from])
      freeze_time do
        assert_enqueued_emails 1 do
          assert_enqueued_email_with OrderMailer, transition[:mail], args: [ @order ] do
            patch transition_path(transition)
          end
        end
        assert_response :see_other
        assert_redirected_to admin_order_path(@order)
        assert_equal transition[:to], @order.reload.status
        assert_equal Time.current, @order.public_send(transition[:timestamp]) if transition[:timestamp]
        assert_equal OrderMailDeliveryJob, enqueued_jobs.last[:job]

        original = @order.attributes
        travel 1.hour
        assert_no_enqueued_emails { patch transition_path(transition) }
        assert_response :see_other
        assert_equal original, @order.reload.attributes
      end
    end
  end

  test "invalid transitions from every other status are rejected without changes or emails" do
    sign_in users(:admin)
    @transitions.each do |transition|
      (Order.statuses.keys - [ transition[:from], transition[:to] ]).each do |status|
        @order.update!(status: status)
        original = @order.attributes
        assert_no_enqueued_emails { patch transition_path(transition) }
        assert_response :unprocessable_entity
        assert_select ".alert-danger", text: "Impossible de passer du statut « #{I18n.t("orders.statuses.#{status}")} » au statut « #{I18n.t("orders.statuses.#{transition[:to]}")} »."
        assert_equal original, @order.reload.attributes
      end
    end
  end

  test "customers cannot perform any transition" do
    sign_in users(:customer)
    @transitions.each do |transition|
      @order.update!(status: transition[:from])
      original = @order.attributes
      assert_no_enqueued_emails { patch transition_path(transition) }
      assert_response :forbidden
      assert_equal original, @order.reload.attributes
    end
  end

  test "unauthenticated visitors cannot perform any transition" do
    @transitions.each do |transition|
      @order.update!(status: transition[:from])
      original = @order.attributes
      assert_no_enqueued_emails { patch transition_path(transition) }
      assert_redirected_to new_user_session_path
      assert_equal original, @order.reload.attributes
    end
  end

  test "admin permissions are rechecked before transitions" do
    admin = users(:admin)
    sign_in admin
    get admin_order_path(@order)
    assert_response :success
    admin.update!(admin: false)
    assert_no_enqueued_emails { patch cancel_admin_order_path(@order) }
    assert_response :forbidden
    assert @order.reload.pending?
  end

  test "show displays only the valid transition button and index has none" do
    sign_in users(:admin)
    labels = { cancel: "Annuler la commande", mark_sent: "Marquer comme expédiée", mark_done: "Marquer comme terminée" }
    Order.statuses.keys.each do |status|
      @order.update!(status: status)
      get admin_order_path(@order)
      assert_response :success
      @transitions.each do |transition|
        valid = status == transition[:from]
        if valid
          assert_select "form[action=?]", transition_path(transition), count: 1 do
            assert_select "input[name='_method'][value='patch']"
            assert_select "button", text: labels.fetch(transition[:action])
          end
        else
          assert_select "form[action=?]", transition_path(transition), count: 0
        end
      end
    end
    get admin_orders_path
    @transitions.each do |transition|
      assert_select "form[action=?]", transition_path(transition), count: 0
    end
  end

  test "transition requests cannot mass update financial fields or choose another status" do
    sign_in users(:admin)
    @order.update!(status: :paid, subtotal_cents: 2400, discount_cents: 100, shipping_cents: 500, total_cents: 2800)
    original = @order.attributes.except("status", "sent_at", "updated_at")
    patch mark_sent_admin_order_path(@order), params: { order: { status: "done", subtotal_cents: 1,
      discount_cents: 0, shipping_cents: 0, total_cents: 1, sent_at: "2000-01-01", customer_email: "other@example.com" } }
    assert_response :see_other
    assert @order.reload.sent?
    assert_equal original, @order.attributes.except("status", "sent_at", "updated_at")
  end

  test "Stripe failure is an explicit cancellation error and cannot send a cancellation email" do
    sign_in users(:admin)
    @order.update!(stripe_checkout_session_id: "cs_test_order")
    config = Rails.application.config.x.stripe
    previous = config.secret_key
    config.secret_key = "sk_test_stub"
    sessions = Object.new
    sessions.define_singleton_method(:retrieve) { |_| raise Stripe::APIConnectionError, "Simulated failure" }
    with_stripe_sessions(sessions) do
      assert_no_enqueued_emails { patch cancel_admin_order_path(@order) }
    end
    assert_response :unprocessable_entity
    assert_select ".alert-danger", text: /La commande reste active/
    assert @order.reload.pending?
  ensure
    config.secret_key = previous
  end

  test "payment incidents are visible to existing administrators without reopening the order" do
    sign_in users(:admin)
    @order.update!(status: :cancelled)
    @order.stripe_payment_incidents.create!(stripe_event_id: "evt_admin", event_type: "checkout.session.completed",
      checkout_session_id: "cs_admin", payment_intent_id: "pi_admin", amount_cents: 2400, currency: "eur")
    get admin_order_path(@order)
    assert_response :success
    assert_select ".alert-danger", text: /Vérification administrative requise/
    assert_select "section[aria-label='Incident de paiement']", text: /evt_admin/
    assert_select "section[aria-label='Incident de paiement']", text: /pi_admin/
    assert_select "form[action=?]", mark_sent_admin_order_path(@order), count: 0
    get admin_orders_path
    assert_select "td", text: /Paiement à vérifier/
  end

  private

  def transition_path(transition)
    public_send("#{transition[:action]}_admin_order_path", @order)
  end
end
