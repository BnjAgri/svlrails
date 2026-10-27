email_env = ENV
if Rails.env.production?
  require_relative "../../lib/production_configuration"
  require_relative "../../lib/order_smtp_delivery"
  email_env = ProductionConfiguration.gmail_environment(env: ENV)
end

Rails.application.config.x.order_email.admin_email = email_env["ADMIN_EMAIL"].presence || Rails.application.credentials.dig(:email, :admin)
Rails.application.config.x.order_email.from = email_env["MAILER_FROM"].presence || Rails.application.credentials.dig(:email, :from)

if Rails.env.production?
  # Asset builds have no runtime credentials. Never set this flag on a dyno.
  unless ENV["SECRET_KEY_BASE_DUMMY"].present?
    Rails.application.config.action_mailer.smtp_settings = ProductionConfiguration.gmail_smtp_settings(env: email_env,
      mailer_from: Rails.application.config.x.order_email.from,
      admin_email: Rails.application.config.x.order_email.admin_email)
    Rails.application.secret_key_base
  end

  Rails.application.config.action_mailer.delivery_method = :order_smtp
  Rails.application.config.action_mailer.raise_delivery_errors = true
  smtp_settings = Rails.application.config.action_mailer.smtp_settings || {}
  ActiveSupport.on_load(:action_mailer) do
    add_delivery_method :order_smtp, OrderSmtpDelivery, smtp_settings
    self.smtp_settings = smtp_settings
    self.delivery_method = :order_smtp
    self.raise_delivery_errors = true
  end
end
