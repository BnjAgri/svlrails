Rails.application.config.x.stripe.secret_key = ENV["STRIPE_SECRET_KEY"].presence || Rails.application.credentials.dig(:stripe, :secret_key)
Rails.application.config.x.stripe.publishable_key = ENV["STRIPE_PUBLISHABLE_KEY"].presence || Rails.application.credentials.dig(:stripe, :publishable_key)
# Reserved for the future webhook integration; not used to confirm payments yet.
Rails.application.config.x.stripe.webhook_secret = ENV["STRIPE_WEBHOOK_SECRET"].presence || Rails.application.credentials.dig(:stripe, :webhook_secret)
