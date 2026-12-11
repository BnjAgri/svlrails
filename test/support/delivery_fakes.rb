# Test-only invented addresses and services. Never loaded by application code.
module DeliveryFakes
  def self.attributes
    { mode: "relay", first_name: "Alice", last_name: "Exemple", phone: "0600000000",
      country_code: "FR", street: "1 rue Fictive", postcode: "84000", city: "Ville de test" }
  end

  class Resolver
    attr_accessor :overrides
    attr_reader :calls

    def initialize
      @overrides, @calls = {}, []
    end

    def resolve(address:)
      @calls << address
      address.merge("department_code" => "84", "reference" => "test-address-1", "source" => "test-resolver",
        "verified" => true, "simulated" => true).merge(overrides).deep_dup
    end
  end

  class Provider
    attr_accessor :overrides, :empty, :failure, :kind
    attr_reader :verifications, :searches

    def initialize(kind: "relay")
      @kind, @overrides, @empty, @verifications, @searches = kind, {}, false, [], []
    end

    def search(address:)
      raise failure if failure
      @searches << address
      empty ? [] : [ choice(address) ]
    end

    def verify(address:, **options)
      raise failure if failure
      @verifications << options
      choice(address)
    end

    def choice(address)
      result = { "country_code" => "FR", "department_code" => "84", "reference" => "000042",
        "name" => "Relais fictif de test", "street" => "2 place Fictive", "postcode" => "84000", "city" => "Ville de test",
        "kind" => kind, "service_code" => "TEST-SERVICE", "contract_reference" => "TEST-CONTRACT",
        "source" => "test-provider", "destination_reference" => address.fetch("reference"),
        "verified" => true, "simulated" => true, "available" => true, "contract_validated" => true, "phone_required" => false }
      if kind == "home"
        result.merge!(address.slice("country_code", "department_code", "street", "postcode", "city"))
        result["name"] = "Domicile fictif de test"
      end
      result.merge(overrides).deep_dup
    end
  end

  # Fictional addresses and positions for the pickup selector.
  class NearbyPoints < Provider
    def search(address:)
      return [] if address["street"] == "90 rue Fictive"
      raise Timeout::Error if address["street"] == "99 rue Fictive"

      [ choice(address), locker(address) ]
    end

    def verify(address:, reference:, **)
      reference == "000043" ? locker(address) : choice(address)
    end

    def choice(address)
      super.merge("position" => { "latitude" => 43.951, "longitude" => 4.798 })
    end

    private

    def locker(address)
      choice(address).merge("kind" => "locker", "name" => "Locker fictif de test", "reference" => "000043",
        "street" => "20 avenue Fictive", "position" => { "latitude" => 43.943, "longitude" => 4.816 })
    end
  end

  def self.map_resolver
    Resolver.new.tap { |resolver| resolver.overrides["position"] = { "latitude" => 43.947, "longitude" => 4.805 } }
  end

  def self.preparation(resolver: Resolver.new, relay: Provider.new, home: Provider.new(kind: "home"), **options)
    Delivery::Preparation.new(address_resolver: resolver, relay_provider: relay, home_provider: home,
      simulation: true, **options)
  end
end
