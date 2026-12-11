require "digest"

# Server capability, never constructed from HTTP parameters. The database fence
# is deliberate: the ordinary development database cannot be used for rehearsal.
class StripeSandboxAccess
  Closed = CommercialCheckoutAccess::Closed
  DATABASE = "svlrails_stripe_sandbox"
  API_VERSION = "2026-08-26.dahlia"

  attr_reader :run

  def self.environment!
    config = Rails.application.config.x.stripe
    unless Rails.env.development? && ENV["SVL_STRIPE_SANDBOX"] == "21OB2" &&
        database_name == DATABASE && config.secret_key.to_s.match?(/\Ask_test_[A-Za-z0-9]+\z/) &&
        config.publishable_key.to_s.match?(/\Apk_test_[A-Za-z0-9]+\z/) &&
        config.webhook_secret.to_s.start_with?("whsec_") &&
        Stripe.logger.nil? && Stripe.log_level.nil? &&
        ENV["SVL_STRIPE_SANDBOX_ACCOUNT"].to_s.match?(/\Aacct_[A-Za-z0-9]+\z/)
      raise Closed, "Recette réservée à development, base dédiée, activation et clés sandbox explicites."
    end
    true
  end

  def self.database_name
    Order.connection.select_value("SELECT current_database()")
  end

  def self.confirm!(confirmation)
    environment!
    unless confirmation == "SANDBOX #{ENV.fetch('SVL_STRIPE_SANDBOX_ACCOUNT')}"
      raise Closed, "Confirmation opérateur sandbox requise."
    end
  end

  def self.for_order(order)
    environment!
    run = StripeSandboxRun.find_by(order_id: order.id)
    raise Closed, "Commande de recette absente." unless run
    new(run).tap { |access| access.verify!(order: order) }
  end

  def self.for_run(run)
    new(run).tap(&:verify!)
  end

  def initialize(run)
    @run = run
  end
  private_class_method :new

  def verify!(order: nil)
    self.class.environment!
    @run.reload
    unless @run.proven? && @run.account_id == ENV["SVL_STRIPE_SANDBOX_ACCOUNT"] &&
        @run.key_fingerprint == Digest::SHA256.hexdigest(Rails.application.config.x.stripe.secret_key) &&
        @run.product.sku == @run.reference && @run.promotion_code.code == @run.reference.upcase
      raise Closed, "Provenance sandbox invalide."
    end
    verify_order!(order) if order
    true
  end

  def attach!(order)
    verify!
    @run.with_lock do
      raise Closed, "Cette recette possède déjà une commande." if @run.order_id
      verify_synthetic!(order)
      @run.order = order
      @run.seal!
    end
  end

  def verify_order!(order)
    raise Closed, "La commande ne correspond pas à la recette." unless @run.order_id == order.id
    verify_synthetic!(order)
  end

  def verify_attempt!(attempt)
    unless attempt.api_version == API_VERSION && attempt.configuration_snapshot["livemode"] == false &&
        attempt.configuration_snapshot["reference"] == @run.reference && attempt.request_payload["customer_email"] == @run.email &&
        attempt.idempotency_key == "sandbox-#{@run.reference}-order-#{@run.order_id}-generation-#{attempt.generation}"
      raise Closed, "Configuration Stripe de recette incohérente."
    end
  end

  def verify_synthetic!(order)
    unless order.commercial_version.present? && order.user_id.nil? && order.customer_email == @run.email &&
        order.shipping_first_name == "Recette" && order.shipping_last_name == "Sandbox" &&
        order.shipping_address == "1 rue Fictive" && order.shipping_postcode == "84000" && order.shipping_city == "Ville de test" &&
        order.order_items.pluck(:product_id) == [ @run.product_id ] &&
        order.delivery_snapshot.dig("selection", "test_data") == true &&
        order.promotion_snapshot.is_a?(Hash) && order.promotion_snapshot["code"] == @run.reference.upcase
      raise Closed, "Les données ne sont pas celles de la recette synthétique."
    end
  end
end
