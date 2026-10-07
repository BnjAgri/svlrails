Rails.application.config.x.order_email.admin_email = ENV["ADMIN_EMAIL"].presence || Rails.application.credentials.dig(:email, :admin)
Rails.application.config.x.order_email.from = ENV["MAILER_FROM"].presence || Rails.application.credentials.dig(:email, :from)

if Rails.env.production?
  Rails.application.config.action_mailer.delivery_method = :smtp
  Rails.application.config.action_mailer.raise_delivery_errors = true
  Rails.application.config.action_mailer.smtp_settings = {
    address: ENV.fetch("SMTP_ADDRESS", "localhost"),
    port: ENV.fetch("SMTP_PORT", 587).to_i,
    domain: ENV["SMTP_DOMAIN"],
    user_name: ENV["SMTP_USERNAME"],
    password: ENV["SMTP_PASSWORD"],
    authentication: ENV.fetch("SMTP_AUTHENTICATION", "plain"),
    enable_starttls_auto: true
  }.compact
end
