enabled = ENV.fetch("RECIPE_ACCESS_ENABLED", "false")
unless %w[true false].include?(enabled)
  raise ArgumentError, "RECIPE_ACCESS_ENABLED doit être true ou false."
end

if enabled == "true"
  require_relative "../../lib/private_recipe_access"
  # Both anchors precede Static, MethodOverride, controllers and request logging.
  anchor = Rails.application.config.assume_ssl ? ActionDispatch::AssumeSSL : Rack::Sendfile
  Rails.application.config.middleware.insert_before anchor, PrivateRecipeAccess
end
