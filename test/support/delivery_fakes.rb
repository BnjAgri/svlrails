# Test-only invented addresses and services. Never loaded by application code.
module DeliveryFakes
  def self.attributes
    { mode: "relay", first_name: "Alice", last_name: "Exemple", phone: "0600000000",
      country_code: "FR", street: "1 rue Fictive", postcode: "84000", city: "Ville de test" }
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
        "source" => "test-provider",
        "verified" => true, "simulated" => true, "available" => true, "contract_validated" => true, "phone_required" => false }
      if kind == "home"
        result.merge!(address.slice("country_code", "department_code", "street", "postcode", "city"))
        result["name"] = "Domicile fictif de test"
      end
      result.merge(overrides).deep_dup
    end
  end

  # Fictional results for the pickup selector.
  class NearbyPoints < Provider
    def search(address:)
      return [] if address["street"] == "90 rue Fictive"
      raise Timeout::Error if address["street"] == "99 rue Fictive"

      [ choice(address), locker(address) ]
    end

    def verify(address:, reference:, **)
      reference == "000043" ? locker(address) : choice(address)
    end

    private

    def locker(address)
      choice(address).merge("kind" => "locker", "name" => "Locker fictif de test", "reference" => "000043",
        "street" => "20 avenue Fictive")
    end
  end

  def self.preparation(relay: Provider.new, home: Provider.new(kind: "home"), **options)
    Delivery::Preparation.new(relay_provider: relay, home_provider: home,
      simulation: true, **options)
  end
end
