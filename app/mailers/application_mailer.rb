class ApplicationMailer < ActionMailer::Base
  default from: -> {
    Rails.application.config.x.order_email.from.presence ||
      raise(ArgumentError, "Configure MAILER_FROM or email.from credentials")
  }
end
