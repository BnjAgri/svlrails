# Entirely synthetic; deliberately has no provider, HTTP client or fallback.
class StripeSandboxDelivery
  ATTRIBUTES = { mode: "relay", first_name: "Recette", last_name: "Sandbox", phone: "0600000000",
    country_code: "FR", street: "1 rue Fictive", postcode: "84000", city: "Ville de test" }.freeze

  attr_reader :policy, :parcels

  def initialize(access)
    @access = access
    access.verify!
    @policy = CommercialPolicy.new(YAML.safe_load_file(Rails.root.join("config/commercial_policy_21l_draft.yml"), aliases: false))
    configuration = Delivery::SendcloudConfiguration.new(shipping_option_code: "mondial_relay:sandbox-never-dispatched",
      contract_mode: "sendcloud", weight_grams: "999", length_cm: "30", width_cm: "20", height_cm: "10",
      sender_street: "1 rue Fictive", sender_postcode: "84000", sender_city: "Ville de test",
      parcel_validation_reference: access.run.reference)
    @profile = Delivery::CartParcelProfiles::Profile.new(contents: { access.run.product.sku => 2 },
      configuration: configuration, reference: access.run.reference, validation_state: "validated", diagnostics_only: false)
    @parcels = Delivery::CartParcelProfiles.new(profiles: [ @profile ])
  end

  def select(request, token:, owner:)
    @access.verify!
    unless request.attributes == Delivery::Request.new(ATTRIBUTES).attributes && token == @access.run.reference &&
        owner.is_a?(String) && owner.match?(/\A[a-f0-9]{64}\z/)
      raise CommercialCheckoutAccess::Closed, "Livraison de recette synthétique uniquement."
    end
    address = request.address_attributes.merge("department_code" => "84", "reference" => @access.run.reference,
      "source" => "stripe-sandbox-synthetic")
    { "snapshot_version" => "21L-selection-v1", "policy_version" => policy.version, "mode" => "relay",
      "recipient" => request.attributes.slice("first_name", "last_name", "phone"), "search_address" => address,
      "service" => address.merge("reference" => @access.run.reference, "name" => "Relais fictif sandbox",
        "kind" => "relay", "service_code" => "NO-SHIPMENT", "contract_reference" => @profile.configuration.profile_reference),
      "checked_at" => Time.current.utc.iso8601(6), "test_data" => true, "commercial_checkout_enabled" => false }
  end
end
