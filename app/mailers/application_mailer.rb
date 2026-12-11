class ApplicationMailer < ActionMailer::Base
  default from: -> {
    Rails.application.config.x.order_email.from.presence ||
      raise(ArgumentError, "Configurez MAILER_FROM ou les credentials email.from")
  }
  default reply_to: -> { Rails.application.config.x.order_email.from }
end
