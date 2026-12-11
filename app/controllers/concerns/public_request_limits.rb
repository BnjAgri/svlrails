module PublicRequestLimits
  extend ActiveSupport::Concern

  class_methods do
    def limit_public_requests(to:, within:, by: :rate_limit_ip, **options)
      rate_limit to: to, within: within, by: by, store: PublicRequestLimits, with: :render_request_limit, **options
    end
  end

  def self.increment(...)
    Rails.cache.increment(...)
  end

  private

  def rate_limit_ip
    rate_limit_digest(request.remote_ip)
  end

  def rate_limit_email
    fields = params[:user]
    email = fields[:email] if fields.is_a?(ActionController::Parameters)
    normalized = email.strip.downcase.presence if email.is_a?(String)
    normalized = nil if normalized && normalized.bytesize > 254
    rate_limit_digest(normalized || request.remote_ip)
  end

  def rate_limit_digest(value)
    key = Rails.application.key_generator.generate_key("public-request-limits", 32)
    OpenSSL::HMAC.hexdigest("SHA256", key, value)
  end

  def render_request_limit
    response.headers["Cache-Control"] = "private, no-store"
    render plain: "Trop de demandes. Veuillez patienter avant de réessayer.", status: :too_many_requests
  end
end
