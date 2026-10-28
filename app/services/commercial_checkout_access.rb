# Opening sales is independent of Stripe configuration and never selected by HTTP.
class CommercialCheckoutAccess
  class Closed < StandardError; end

  def self.public!
    unless Rails.env.production? && ENV["COMMERCIAL_CHECKOUT_ENABLED"] == "true" &&
        ENV["SVL_STRIPE_SANDBOX"].blank? && ENV["SVL_STRIPE_SANDBOX_ACCOUNT"].blank? &&
        ENV["COMMERCIAL_CHECKOUT_DATABASE"].present? &&
        !%w[svlrails_stripe_sandbox svlrails_sendcloud_e4bis].include?(ENV["COMMERCIAL_CHECKOUT_DATABASE"]) &&
        Order.connection.select_value("SELECT current_database()") == ENV["COMMERCIAL_CHECKOUT_DATABASE"]
      raise Closed, "Le checkout commercial est fermé."
    end
    StripeCheckoutRequest::Settings.load
  rescue StripeCheckoutRequest::Invalid
    raise Closed, "La configuration du checkout commercial n’est pas qualifiée."
  end

  def self.open?
    public!
    true
  rescue Closed
    false
  end

  def self.test_only!
    raise Closed, "Interface réservée aux tests." unless Rails.env.test?
  end

  def self.rehearsal!(sandbox: nil, order: nil)
    if sandbox
      raise Closed, "Capacité sandbox invalide." unless sandbox.instance_of?(StripeSandboxAccess)
      sandbox.verify!(order: order)
    elsif Rails.env.test?
      test_only!
    else
      public!
      live_order!(order) if order
    end
  end

  def self.live_order!(order, require_generation: false)
    attempts = order.stripe_checkout_attempts
    unless order.commercial_version.present? && !order.stripe_sandbox_run &&
        order.delivery_snapshot.dig("selection", "test_data") == false &&
        attempts.all? { |attempt| attempt.configuration_snapshot["livemode"] == true } &&
        (!require_generation || attempts.any?)
      raise Closed, "Commande hors du contrat live."
    end
  end

  # Closing new sales must not interrupt settlement of already emitted payments.
  def self.settlement!(sandbox:, order:)
    if sandbox || Rails.env.test?
      sandbox ? rehearsal!(sandbox: sandbox, order: order) : test_only!
    else
      live_order!(order, require_generation: true)
    end
  end

  def self.historical!(order)
    raise Closed, "Cette action historique ne traite pas le contrat commercial." if order.commercial_version.present?
  end
end
