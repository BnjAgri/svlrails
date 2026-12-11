class ApplicationController < ActionController::Base
  include PublicRequestLimits

  layout :frontend_layout

  before_action :configure_permitted_parameters, :private_customer_response, if: :devise_controller?

  # Purchases must remain available to guests. Never require authentication globally.
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  protected

  def after_sign_in_path_for(user, fallback: nil)
    location = stored_location_for(user)
    return order_history_path if params[:account_destination] == "orders"

    location || fallback || super(user)
  end

  def private_customer_response
    response.headers["Cache-Control"] = "private, no-store"
    response.headers["X-Robots-Tag"] = "noindex, nofollow"
    response.headers["Referrer-Policy"] = "same-origin"
  end

  # Use the storefront for customer authentication, including direct links.
  def frontend_layout
    devise_controller? || %w[home articles products carts orders].include?(controller_path) ? "public" : "application"
  end

  def configure_permitted_parameters
    profile_fields = %i[first_name last_name address postcode city]
    devise_parameter_sanitizer.permit(:sign_up, keys: profile_fields)
    devise_parameter_sanitizer.permit(:account_update, keys: profile_fields)
  end
end
