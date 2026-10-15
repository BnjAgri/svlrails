class ApplicationController < ActionController::Base
  layout :frontend_layout

  before_action :configure_permitted_parameters, if: :devise_controller?

  # Purchases must remain available to guests. Never require authentication globally.
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  protected

  # Explicitly select the storefront; admin and Devise keep the original layout.
  def frontend_layout
    %w[home articles products carts checkouts orders].include?(controller_path) ? "public" : "application"
  end

  def configure_permitted_parameters
    profile_fields = %i[first_name last_name address postcode city]
    devise_parameter_sanitizer.permit(:sign_up, keys: profile_fields)
    devise_parameter_sanitizer.permit(:account_update, keys: profile_fields)
  end
end
