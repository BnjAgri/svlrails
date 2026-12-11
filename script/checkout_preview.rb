# Run from the repository with bundle exec ruby script/checkout_preview.rb.
require "uri"

socket = ENV.fetch("PGHOST", "/var/run/postgresql")
abort "Utiliser un dossier de socket PostgreSQL local (PGHOST)." unless socket.start_with?("/") && File.directory?(socket)
ENV.delete("PGSERVICE")
ENV["RAILS_ENV"] = "test"
ENV["INITIAL_ADMIN_EMAIL"] = ""
ENV["INITIAL_ADMIN_PASSWORD"] = ""
ENV["DATABASE_URL"] = "postgresql:///svlrails_checkout_preview?host=#{URI.encode_www_form_component(socket)}"
require_relative "../config/environment"
require_relative "../test/support/commercial_checkout_ui"
require "rackup"
require "rack/handler/puma"

CommercialCheckoutAccess.test_only!
ActiveRecord::Tasks::DatabaseTasks.prepare_all
unless Order.connection.select_value("SELECT current_database()") == "svlrails_checkout_preview" &&
    Order.connection.select_value("SELECT inet_server_addr() IS NULL")
  abort "La recette exige la base locale svlrails_checkout_preview."
end

module CheckoutPreview
  SENDCLOUD_PICKER = ENV["CHECKOUT_PREVIEW_SENDCLOUD"] == "1"

  module PickerHelper
    def checkout_pickup_key
      Delivery::SendcloudConfiguration.picker_public_key
    end
  end

  def self.sendcloud_configuration
    return unless SENDCLOUD_PICKER

    # Use the measured two-pot parcel with the fictitious basket in this preview.
    configuration = Delivery::SendcloudConfiguration.load.with_parcel(parcel: {
      "weight" => { "value" => "620", "unit" => "g" },
      "dimensions" => { "length" => "24", "width" => "28", "height" => "5", "unit" => "cm" }
    }, reference: "RECETTE-DUO-OWNER-21PB-E5")
    unless Delivery::SendcloudConfiguration.picker_public_key && configuration.configured? && configuration.parcel_configured?
      abort "La recette Sendcloud exige les clés de l’intégration et une configuration colis avec rue, code postal et commune expéditeur."
    end
    configuration
  end

  class PaymentSessions
    include StripeCheckoutPreparationHelpers

    def initialize
      @expired = Set.new
    end

    def create(payload, _options)
      order = Order.find(payload.fetch("client_reference_id"))
      attempt = order.stripe_checkout_attempts.order(:generation).last
      remote_session(attempt, id: "cs_test_preview_#{attempt.id}")
    end

    def retrieve(id, _params, _options)
      attempt = StripeCheckoutAttempt.find_by!(stripe_session_id: id)
      remote_session(attempt, status: @expired.include?(id) ? "expired" : "open")
    end

    def expire(id, _params, _options)
      @expired.add(id)
    end
  end

  module LocalRedirect
    private

    def redirect_to_stripe
      super
      if response.status == 303 && response.location&.start_with?("https://checkout.stripe.com/")
        response.location = checkout_preview_payment_url(attempt_token: @attempt.token)
      end
    end
  end
end

class CheckoutPreviewController < CommercialCheckoutsController
  include StripeCheckoutPreparationHelpers
  before_action :load_owned_order, only: [ :simulate ]

  def start
    render inline: <<~ERB, layout: "public"
      <main class="container py-4">
        <h1>Recette locale du checkout</h1>
        <p>Le panier et le paiement Stripe sont simulés.</p>
        <% if CheckoutPreview::SENDCLOUD_PICKER %>
          <p>Le sélecteur consulte les points Mondial Relay dans Sendcloud. Utilisez des coordonnées de test.</p>
        <% else %>
          <p>La livraison à domicile est simulée. La sélection des points de retrait nécessite le mode Sendcloud.</p>
        <% end %>
        <%= button_to "Préparer le panier de recette", checkout_preview_fill_path, class: "btn svl-shop-button" %>
      </main>
    ERB
  end

  def fill
    reset_session
    SessionCart.new(session).add(CommercialCheckoutUi.fixture.product.id, 2)
    redirect_to cart_path, status: :see_other
  end

  def simulate
    @generation = @order.stripe_checkout_attempts.order(:generation).last
    return redirect_to_order("Consultez l’état de votre paiement.") unless @order.pending? && @generation&.open?

    unless request.post?
      return render inline: <<~ERB, layout: "public"
        <main class="container py-4">
          <h1>Paiement simulé</h1>
          <p>Montant de la commande <strong><%= shop_price(@order.total_cents) %></strong></p>
          <%= form_with url: checkout_preview_payment_path, data: { turbo: false } do %>
            <%= hidden_field_tag :attempt_token, @attempt.token %>
            <div class="d-flex gap-2 flex-wrap">
              <%= button_tag "Simuler un paiement confirmé", name: "result", value: "paid", class: "btn svl-shop-button" %>
              <%= button_tag "Simuler un paiement en attente", name: "result", value: "pending", class: "btn btn-outline-primary" %>
              <%= button_tag "Interrompre le paiement", name: "result", value: "cancel", class: "btn btn-outline-primary" %>
            </div>
          <% end %>
        </main>
      ERB
    end

    return head :unprocessable_content unless %w[paid pending cancel].include?(params[:result])
    if params[:result] == "paid"
      event = remote_session(@generation, status: "complete", payment_status: "paid",
        payment_intent: "pi_test_preview_#{@generation.id}").to_hash.deep_stringify_keys.merge("object" => "checkout.session")
      ProcessStripeWebhook.for_test("id" => "evt_test_preview_#{@generation.id}", "type" => "checkout.session.completed",
        "livemode" => false, "data" => { "object" => event }).call
    end
    redirect_to status_commercial_checkout_path(attempt_token: @attempt.token,
      return: params[:result] == "cancel" ? "cancel" : "success"), status: :see_other
  end
end

configuration = CheckoutPreview.sendcloud_configuration
http_json = Delivery::HttpJson.method(:new)
Delivery::HttpJson.define_singleton_method(:new) do |service:, **options|
  unless configuration && %i[points shipping addresses].include?(service)
    raise "Cette connexion fournisseur est désactivée pendant la recette."
  end
  http_json.call(service: service, **options)
end
Stripe::StripeClient.define_singleton_method(:new) { |*| raise "Stripe est simulé pendant la recette." }

product = Product.find_or_initialize_by(sku: "RECETTE-CHECKOUT")
product.update!(name: "Pot fictif de recette", slug: "pot-recette-checkout", price_cents: 3000, active: true)
PromotionCode.find_or_initialize_by(code: "RECETTE").update!(fixed_amount_cents: 1, active: true)
fixture = CommercialCheckoutUi::Fixture.new(product, configuration: configuration)
fixture.client = fixture.fake_client(CheckoutPreview::PaymentSessions.new)
fixture.redirect_authorized = true

ActionController::Base.allow_forgery_protection = true
CommercialCheckoutsController.prepend(CheckoutPreview::LocalRedirect)
CommercialCheckoutsController.helper(CheckoutPreview::PickerHelper) if configuration
Rails.application.routes.prepend do
  get "/recette-checkout", to: "checkout_preview#start", as: :checkout_preview
  post "/recette-checkout/panier", to: "checkout_preview#fill", as: :checkout_preview_fill
  match "/recette-checkout/paiement", to: "checkout_preview#simulate", via: [ :get, :post ], as: :checkout_preview_payment
end
Rails.application.reload_routes!

CommercialCheckoutAccess.define_singleton_method(:open?) { true }

app = lambda do |env|
  status, headers, body = Rails.application.call(env)
  frames = configuration ? "https://servicepoints.sendcloud.sc" : "'none'"
  headers["content-security-policy"] = "connect-src 'self'; frame-src #{frames}; style-src 'self' 'unsafe-inline'; font-src 'self' data:; img-src 'self' data:"
  [ status, headers, body ]
end
CommercialCheckoutUi.render_with(fixture) do
  Rackup::Handler.get("puma").run(app, Host: "127.0.0.1", Port: 3100, Threads: "1:1")
end
