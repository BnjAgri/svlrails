class CustomerMailer < Devise::Mailer
  self.delivery_job = OrderMailDeliveryJob
  self.deliver_later_queue_name = :mailers

  default from: -> { Rails.application.config.x.order_email.from.presence || ("recette@example.test" if Rails.env.local?) },
    reply_to: -> { Rails.application.config.x.order_email.from.presence }
end
