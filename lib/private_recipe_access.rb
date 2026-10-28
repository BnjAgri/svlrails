require "rack/auth/basic"
require "digest"

class PrivateRecipeAccess
  def initialize(app, username: ENV["RECIPE_ACCESS_USERNAME"], password: ENV["RECIPE_ACCESS_PASSWORD"])
    unless username.is_a?(String) && username.strip.present? && !username.match?(/[:[:cntrl:]]/)
      raise ArgumentError, "RECIPE_ACCESS_USERNAME doit être renseigné sans deux-points ni caractère de contrôle."
    end
    unless password.is_a?(String) && password.strip.present? && !password.match?(/[[:cntrl:]]/)
      raise ArgumentError, "RECIPE_ACCESS_PASSWORD doit être renseigné sans caractère de contrôle."
    end
    user_digest = Digest::SHA256.hexdigest(username)
    password_digest = Digest::SHA256.hexdigest(password)
    basic = Rack::Auth::Basic.new(app, "Recette privee") do |user, secret|
      ActiveSupport::SecurityUtils.secure_compare(Digest::SHA256.hexdigest(user), user_digest) &
        ActiveSupport::SecurityUtils.secure_compare(Digest::SHA256.hexdigest(secret), password_digest)
    end
    # Redirect before a Basic challenge, before AssumeSSL trusts the proxy.
    @secured_app = ActionDispatch::SSL.new(lambda do |env|
      if env["REQUEST_METHOD"] == "POST" && env["PATH_INFO"] == "/webhooks/stripe"
        app.call(env)
      else
        basic.call(env)
      end
    end)
  end

  def call(env)
    status, headers, body = @secured_app.call(env)
    headers["cache-control"] = "private, no-store"
    [ status, headers, body ]
  end

  def inspect
    "#<PrivateRecipeAccess credentials=[FILTERED]>"
  end
end
