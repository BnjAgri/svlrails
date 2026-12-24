# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :session_id, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  :first_name, :last_name, :customer_search, :address, :postcode, :city, :street, :phone,
  :customer_draft, :commercial_quote_snapshot, :delivery_snapshot, :promotion_snapshot, :request_payload,
  :authorization, :remote_user, :recipe_access_username,
  :message, :purchase_details, :order_reference, :terms_text, :name,
  :data, :_json # Never log full Stripe event objects, including nested metadata.
]

Rails.application.config.filter_redirect << %r{\Ahttps://checkout\.stripe\.com(?::443)?(?:/|\?|\z)}i
