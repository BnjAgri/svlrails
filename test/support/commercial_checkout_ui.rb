require_relative "delivery_fakes"
require_relative "stripe_checkout_preparation_helpers"

# Loaded explicitly by UI tests and the local checkout preview.
module CommercialCheckoutUi
  class Fixture
    include StripeCheckoutPreparationHelpers
    attr_reader :product, :preparation, :relay, :home, :resolver, :parcels, :fiscal
    attr_accessor :client, :redirect_authorized

    def initialize(product, quantity: 2, relay: DeliveryFakes::Provider.new, resolver: DeliveryFakes::Resolver.new, configuration: nil)
      @product = product
      @relay = relay
      @home = DeliveryFakes::Provider.new(kind: "home")
      @resolver = resolver
      config = configuration || Delivery::SendcloudConfiguration.new(shipping_option_code: "mondial_relay:synthetic",
        contract_mode: "sendcloud", weight_grams: "999", length_cm: "30", width_cm: "20", height_cm: "10",
        sender_street: "1 rue Fictive", sender_postcode: "84000", sender_city: "Ville de test",
        parcel_validation_reference: "SYNTHETIC-UI-NOT-OPERATIONAL")
      @relay.overrides["contract_reference"] = config.profile_reference
      @home.overrides["contract_reference"] = config.profile_reference
      @preparation = if configuration
        Delivery::Preparation.build(configuration: configuration)
      else
        DeliveryFakes.preparation(relay: @relay, home: @home, resolver: @resolver)
      end
      profile = Delivery::CartParcelProfiles::Profile.new(contents: { product.sku => quantity }, configuration: config,
        reference: "SYNTHETIC-UI", validation_state: "validated")
      @parcels = Delivery::CartParcelProfiles.new(profiles: [ profile ])
      rule = { rate_bps: 550, reference: "synthetic-only", validation_state: "pending_validation" }
      @fiscal = { version: "test-ui", reference: "synthetic-only", validation_state: "pending_validation",
        products: { product.sku => rule }, shipping: rule.merge(classification: "synthetic-only") }
    end

    def checkout(session, email, attempt_token: nil)
      CommercialCheckout.for_test(session: session, email: email, settings: stripe_settings,
        fiscal: fiscal, parcels: parcels, delivery_factory: ->(_profile) { preparation },
        client: client, attempt_token: attempt_token)
    end
  end

  class << self
    attr_accessor :fixture

    def render_with(fixture)
      raise "Rails test only" unless Rails.env.test?
      self.fixture = fixture
      yield
    ensure
      self.fixture = nil
    end
  end

  module Renderer
    private

    def authorize_commercial_checkout!
      return super unless CommercialCheckoutUi.fixture
      CommercialCheckoutAccess.test_only!
    end

    def checkout_open?
      return super unless CommercialCheckoutUi.fixture
      CommercialCheckoutAccess.test_only!
      true
    end

    def delivery_preparation
      return super unless CommercialCheckoutUi.fixture
      CommercialCheckoutAccess.test_only!
      CommercialCheckoutUi.fixture.preparation
    end

    def checkout_service
      return super unless CommercialCheckoutUi.fixture
      CommercialCheckoutAccess.test_only!
      CommercialCheckoutUi.fixture.checkout(session, @form.email, attempt_token: @attempt&.token)
    end

    def authorize_stripe_redirect!
      return super unless CommercialCheckoutUi.fixture&.redirect_authorized
      CommercialCheckoutAccess.test_only!
    end

    def stripe_redirect_enabled?
      return super unless CommercialCheckoutUi.fixture
      Rails.env.test? && CommercialCheckoutUi.fixture&.redirect_authorized == true
    end
  end
end

raise "Rails test only" unless Rails.env.test?
CommercialCheckoutsController.prepend(CommercialCheckoutUi::Renderer)
