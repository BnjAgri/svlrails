# The simulation is a transactional local ledger, independent of SMTP/queues.
class CommercialCheckoutNotifications
  def self.enqueue(notification, record)
    order = record.is_a?(StripePaymentIncident) ? record.order : record
    run = order.stripe_sandbox_run
    if run
      identity = record.is_a?(StripePaymentIncident) ? "#{record.checkout_session_id}:#{record.payment_intent_id}" : order.id.to_s
      run.stripe_sandbox_notifications.find_or_create_by!(notification: notification.to_s, identity: identity)
    else
      OrderMailer.public_send(notification, record).deliver_later
    end
  end
end
