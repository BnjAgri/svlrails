# Stripe authenticates with a signature, not a browser session or CSRF token.
class StripeWebhooksController < ActionController::API
  def create
    secret = Rails.application.config.x.stripe.webhook_secret
    return head :service_unavailable if secret.blank?

    payload = request.raw_post
    Stripe::Webhook::Signature.verify_header(
      payload, request.headers["Stripe-Signature"], secret,
      tolerance: Stripe::Webhook::DEFAULT_TOLERANCE
    )
    ProcessStripeWebhook.new(JSON.parse(payload)).call
    head :ok
  rescue Stripe::SignatureVerificationError, JSON::ParserError
    head :bad_request
  rescue ProcessStripeWebhook::InvalidEvent
    head :unprocessable_content
  rescue ActiveRecord::RecordNotFound
    head :not_found
  end
end
