module Delivery
  # Deliberately has no live factory or default HTTP client. All operations require
  # an explicit server capability under Rails test; ENV and HTTP cannot enable it.
  class SendcloudLabel
    class Closed < StandardError; end

    def self.for_test(configuration:, client:, points:, shipping:, resolver:, sender_id:, terms_reference:)
      raise Closed, "Création d’étiquette non activée." unless Rails.env.test?
      new(configuration: configuration, client: client, points: points, shipping: shipping,
        resolver: resolver, sender_id: sender_id, terms_reference: terms_reference)
    end
    private_class_method :new

    def initialize(configuration:, client:, points:, shipping:, resolver:, sender_id:, terms_reference:)
      @configuration, @client, @points, @shipping = configuration, client, points, shipping
      @resolver, @sender_id, @terms_reference = resolver, sender_id, terms_reference
    end

    def create!(order:, administrator:, confirmation:, weight_grams: nil)
      authorize!(administrator)
      fail!(:confirmation_required, "Confirmez explicitement la création potentiellement facturable.") unless confirmation == "1"
      # Reuse the payment/cancellation lock; never hold a SQL transaction during HTTP.
      # Advisory lock answers must always come from PostgreSQL, never its query cache.
      Order.uncached do
        StripeOrderLock.synchronize(order) do
          eligible!(order.reload)
          existing = SendcloudShipment.find_by(order: order)
          return existing.ready? ? existing : recover!(existing) if existing

          request = request!(order, weight_grams)
          payload = request.fetch("body")
          intent = nil
          order.with_lock do
            eligible!(order)
            intent = SendcloudShipment.create!(order: order, external_reference: payload.fetch("external_reference_id"), request_payload: request)
          end
          # Intent commits BEFORE sending. Any exception/crash leaves it uncertain.
          result = @client.post("shipments/announce", payload.deep_dup)
          fail!(:uncertain, "Réponse Sendcloud inexploitable. Aucun nouvel achat autorisé.") unless result.is_a?(Hash)
          accept!(intent, result.fetch("data"))
        end
      end
    rescue StripeOrderLock::Busy
      fail!(:busy, "Une opération est en cours. Reprenez cette même commande.")
    rescue Preparation::Error
      raise
    rescue Timeout::Error, IOError, KeyError, TypeError, SocketError, SystemCallError
      fail!(:uncertain, "Résultat Sendcloud incertain. Reprenez cette commande pour rechercher l’expédition existante, sans nouvel achat.")
    end

    def download!(order:, administrator:, paper_size:)
      authorize!(administrator)
      fail!(:invalid_document, "Choisissez le format A4 ou A6.") unless %w[A4 A6].include?(paper_size)
      shipment = SendcloudShipment.find_by(order: order)
      fail!(:missing_label, "Aucune étiquette confirmée pour cette commande.") unless shipment&.ready?
      # Reconstruct the documented path from the persisted parcel ID. Never follow
      # a provider URL or redirect, and never call an announcement to obtain a PDF.
      response = @client.document("parcels/#{shipment.parcel_id}/documents/label",
        { dpi: 72, paper_size: paper_size }, accept: "application/pdf")
      body = response.fetch(:body)
      unless response[:status] == 200 && response[:content_type] == "application/pdf" && body.is_a?(String) &&
          body.bytesize <= HttpJson::MAX_BYTES && body.b.start_with?("%PDF-")
        fail!(:invalid_document, "Le document reçu n’est pas un PDF exploitable.")
      end
      body
    rescue Timeout::Error, IOError, KeyError, TypeError
      fail!(:invalid_document, "Le PDF n’est pas disponible. Réessayez le téléchargement sans recréer l’étiquette.")
    end

    private

    def authorize!(administrator)
      raise Closed, "Création d’étiquette non activée." unless Rails.env.test?
      fail!(:forbidden, "Accès administrateur requis.") unless administrator.is_a?(User) && User.where(id: administrator.id, admin: true).exists?
      if Order.connection.transaction_open?
        fail!(:sql_transaction, "La vérification externe doit être effectuée hors transaction SQL.")
      end
    end

    def eligible!(order)
      unless %w[paid sent done].include?(order.status) && order.paid_at && !order.payment_review_required? &&
          !order.stripe_checkout_attempts.where(status: :review).exists?
        fail!(:unpaid_order, "La commande doit être payée, non annulée et sans incident financier bloquant.")
      end
    end

    def request!(order, weight)
      selection = order.delivery_snapshot.fetch("selection")
      unless selection.is_a?(Hash) && %w[service recipient search_address].all? { |field| selection[field].is_a?(Hash) }
        fail!(:incomplete_order, "Les données de livraison enregistrées sont incomplètes.")
      end
      fail!(:unsupported_mode, "Le mode enregistré doit être un Point Relais ou Locker vérifiable.") unless selection["mode"] == "relay"
      service = selection.fetch("service")
      recipient = Request.new(mode: selection["mode"], first_name: order.shipping_first_name, last_name: order.shipping_last_name,
        street: order.shipping_address, postcode: order.shipping_postcode, city: order.shipping_city,
        country_code: selection.fetch("search_address").fetch("country_code"), phone: selection.fetch("recipient")["phone"])
      unless recipient.valid? && order.customer_email.to_s.match?(URI::MailTo::EMAIL_REGEXP) &&
          recipient.phone.delete(" .-").match?(/\A(?:0|\+33)[67]\d{8}\z/)
        fail!(:invalid_recipient, "Complétez l’identité, l’adresse, l’email et le mobile du destinataire.")
      end
      packaging = PackagingSelector.load.for_order_items(order.order_items.includes(:product))
      parcel = SendcloudParcelPreparation.new.call(selection: packaging, weight_grams: weight)["parcel"]
      fail!(:manual_parcel, "Le contenu ou l’emballage nécessite une préparation manuelle avant création.") unless parcel
      config = @configuration.with_parcel(parcel: parcel, shipping_option_code: service.fetch("service_code"))
      config.authorization
      fail!(:not_configured, "La configuration Sendcloud et les conditions de transport doivent être complètes.") unless config.parcel_configured? && @terms_reference.is_a?(String) && @terms_reference.present?
      sender!
      provider = SendcloudRelay.new(configuration: config, resolver: @resolver, points: @points, shipping: @shipping)
      address = provider.resolve(address: recipient.address_attributes)
      fresh = provider.verify(address: address, country_code: recipient.country_code, reference: service.fetch("reference"), printable: true)
      unless fresh["kind"] == service["kind"] && fresh["service_code"] == service["service_code"] &&
          fresh["sendcloud_contract"] == service["sendcloud_contract"]
        fail!(:changed_service, "Le service ou le contrat enregistré a changé. Vérifiez la commande.")
      end
      contract = fresh["sendcloud_contract"]
      unless config.contract_mode == "sendcloud" && contract && contract["state"] == "active"
        fail!(:contract_not_eligible, "Un contrat broker Sendcloud actif et identifié est requis. Un contrat en validation reste à confirmer.")
      end
      properties = { "shipping_option_code" => config.shipping_option_code }
      # In Sendcloud mode let the API select the verified broker; never invent a direct ID.
      body = { "external_reference_id" => "svl-#{SecureRandom.uuid}", "order_number" => order.id.to_s,
        "from_address" => { "sender_address_id" => @sender_id },
        "to_address" => { "name" => "#{recipient.first_name} #{recipient.last_name}", "address_line_1" => address.fetch("street"),
          "postal_code" => address.fetch("postcode"), "city" => address.fetch("city"), "country_code" => "FR",
          "email" => order.customer_email, "phone_number" => recipient.phone },
        "to_service_point" => { "id" => fresh.fetch("reference") },
        "ship_with" => { "type" => "shipping_option_code", "properties" => properties },
        "parcels" => [ parcel ], "label_details" => { "mime_type" => "application/pdf", "dpi" => 72 } }
      { "body" => body, "verification" => { "contract" => contract, "terms_reference" => @terms_reference, "packaging_id" => packaging["packaging_id"] } }
    rescue KeyError, TypeError
      fail!(:incomplete_order, "Les données de livraison enregistrées sont incomplètes.")
    end

    def sender!
      fail!(:invalid_sender, "L’expéditeur Sendcloud doit être actif et complet.") unless @sender_id.is_a?(Integer) && @sender_id.positive?
      link = nil
      response = @client.get("addresses/sender-addresses", { page_size: 100 }) { |value| link = value }
      entries = response.fetch("data")
      fail!(:invalid_sender, "La liste des expéditeurs doit être complète.") unless link.nil? && entries.is_a?(Array) && entries.all? { |entry| entry.is_a?(Hash) }
      senders = entries.select { |entry| entry["id"] == @sender_id }
      sender = senders.one? && senders.sole
      unless sender && sender["is_active"] == true && sender["country_code"] == "FR" &&
          sender["postal_code"] == @configuration.sender_postcode && sender["address_line_1"] == @configuration.sender_street &&
          sender["city"] == @configuration.sender_city &&
          %w[name address_line_1 postal_code city email phone_number].all? { |field| sender[field].is_a?(String) && sender[field].present? }
        fail!(:invalid_sender, "L’expéditeur Sendcloud doit être actif et complet.")
      end
    end

    def recover!(intent)
      link = nil
      response = @client.get("shipments", { external_reference_id: intent.external_reference, page_size: 2 }) { |value| link = value }
      entries = response.fetch("data")
      unless link.nil? && entries.is_a?(Array) && entries.one?
        fail!(:uncertain, "Expédition non rapprochée. Vérifiez Sendcloud manuellement ; aucun nouvel achat autorisé.")
      end
      accept!(intent, entries.sole)
    end

    def accept!(intent, data)
      fail!(:uncertain, "Réponse Sendcloud inexploitable. Aucun nouvel achat autorisé.") unless data.is_a?(Hash)
      expected = intent.request_payload.fetch("body")
      parcels = data.fetch("parcels")
      parcel = parcels.is_a?(Array) && parcels.one? && parcels.sole
      unless data["external_reference_id"] == intent.external_reference && data["order_number"] == expected["order_number"] &&
          matching_ship_with?(data["ship_with"], expected["ship_with"], intent.request_payload.dig("verification", "contract")) &&
          data.dig("to_service_point", "id") == expected.dig("to_service_point", "id") &&
          data.dig("to_address", "email") == expected.dig("to_address", "email") &&
          data["errors"] == [] && data["id"].is_a?(String) && data["id"].match?(/\A[A-Za-z0-9_-]{1,100}\z/) &&
          parcel && parcel["id"].is_a?(Integer) && parcel["id"].positive? && parcel.dig("status", "code") == "READY_TO_SEND" &&
          matching_parcel?(parcel, expected.fetch("parcels").sole) &&
          parcel["documents"].is_a?(Array) && parcel["documents"].any? { |doc| doc.is_a?(Hash) && (doc["document_type"] || doc["type"]) == "label" }
        fail!(:uncertain, "Réponse Sendcloud non rapprochée. Aucun nouvel achat autorisé.")
      end
      intent.update!(status: "ready", shipment_id: data["id"], parcel_id: parcel["id"])
      intent
    end

    def matching_ship_with?(actual, expected, contract)
      return false unless actual.is_a?(Hash) && actual["type"] == expected["type"] && actual["properties"].is_a?(Hash)
      properties = actual["properties"]
      return false unless properties["shipping_option_code"] == expected.dig("properties", "shipping_option_code")
      expected_id = expected.dig("properties", "contract_id") || contract&.fetch("id")
      !properties.key?("contract_id") || properties["contract_id"] == expected_id
    end

    def matching_parcel?(actual, expected)
      weights = [ actual, expected ].map do |parcel|
        weight = parcel.fetch("weight")
        return false unless %w[g kg].include?(weight["unit"]) && weight["value"].is_a?(String) && weight["value"].match?(/\A\d+(?:\.\d+)?\z/)
        BigDecimal(weight["value"]) * (weight["unit"] == "kg" ? 1000 : 1)
      end
      dimensions = [ actual, expected ].map do |parcel|
        values = parcel.fetch("dimensions")
        return false unless values["unit"] == "cm"
        %w[length width height].map do |axis|
          value = values.fetch(axis)
          return false unless value.is_a?(String) && value.match?(/\A\d+(?:\.\d+)?\z/)
          BigDecimal(value)
        end.sort
      end
      weights.first == weights.last && dimensions.first == dimensions.last
    end

    def fail!(code, message)
      raise Preparation::Error.new(message, code: code), cause: nil
    end
  end
end
