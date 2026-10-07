class OrderMailDeliveryJob < ActionMailer::MailDeliveryJob
  # Solid Queue shares the primary DB: enqueue and status update are one transaction.
  # Do not defer this insert until after commit or switch to a separate queue DB.
  self.enqueue_after_transaction_commit = false
  queue_as :mailers
end
