module Delivery
  # One explicit import and on-demand reads. No label client, history or background work.
  class SendcloudOrders
    INCOMING_URL = "https://app.sendcloud.com".freeze
    TRANSIT_CODES = %w[PICKED_UP_BY_DRIVER TO_SORTING SORTED UNSORTED SORTING SHIPMENT_ON_ROUTE DRIVER_ON_ROUTE AT_CUSTOMS AT_SORTING_CENTRE].freeze
    STATUSES = {
      "READY_TO_SEND" => "Étiquette créée", "ANNOUNCED" => "Étiquette créée", "ANNOUNCED_UNCOLLECTED" => "Étiquette créée",
      "PICKED_UP_BY_DRIVER" => "Expédiée",
      "TO_SORTING" => "En transit", "SORTED" => "En transit", "UNSORTED" => "En transit", "SORTING" => "En transit",
      "SHIPMENT_ON_ROUTE" => "En transit", "DRIVER_ON_ROUTE" => "En transit", "AT_CUSTOMS" => "En transit", "AT_SORTING_CENTRE" => "En transit",
      "AWAITING_CUSTOMER_PICKUP" => "À retirer", "DELIVERED" => "Livrée", "COLLECTED_BY_CUSTOMER" => "Livrée",
      "RETURNED_TO_SENDER" => "Retour à l’expéditeur",
      "DELAYED" => "Incident — retard", "DELIVERY_FAILED" => "Incident — livraison échouée", "COLLECT_ERROR" => "Incident — collecte échouée",
      "UNDELIVERABLE" => "Incident — livraison impossible", "REFUSED_BY_RECIPIENT" => "Incident — colis refusé",
      "EXCEPTION" => "Incident", "ADDRESS_INVALID" => "Incident — adresse invalide", "ANNOUNCEMENT_FAILED" => "Incident — annonce échouée",
      "CANCELLED" => "Étiquette annulée", "CANCELLED_UPSTREAM" => "Étiquette annulée", "CANCELLATION_FAILED" => "Incident — annulation échouée"
    }.freeze

    def self.build
      configuration = Rails.env.test? ? SendcloudConfiguration.new : SendcloudConfiguration.load
      new(http: HttpJson.new(service: :orders, authorization: configuration.authorization))
    end

    def self.importable?(order)
      import_block_reason(order).nil?
    end

    def self.import_block_reason(order)
      return :shipping_blocked if order.shipping_blocked?
      :unpaid_order unless order.payment_recorded? && !order.payment_review_required? &&
        !order.stripe_checkout_attempts.where(status: :review).exists?
    end

    def initialize(http:)
      @http = http
    end

    def import!(order:, administrator:, weight_grams: nil)
      authorize!(administrator)
      Order.uncached do
        StripeOrderLock.synchronize(order) do
          payable!(order.reload)
          return order.sendcloud_order_id if order.sendcloud_order_id
          payload = payload!(order, weight_grams)
          integration_id = order.sendcloud_integration_id || integration!
          order.with_lock do
            payable!(order)
            order.update!(sendcloud_integration_id: integration_id) unless order.sendcloud_integration_id
          end
          payload.fetch("order_details")["integration"] = { "id" => integration_id }
          # A manual retry first reconciles by the original pinned integration/key.
          existing = list!("orders", integration: integration_id, order_id: reference(order), page_size: 2)
          invalid! unless existing.size <= 1
          if existing.one?
            data = existing.sole
          else
            response = @http.post("orders", [ payload ])
            invalid! unless response.is_a?(Hash) && response["data"].is_a?(Array) && response["data"].one?
            data = response["data"].sole
          end
          invalid! unless data.is_a?(Hash) && data["order_id"] == reference(order) && data["order_number"] == order.id.to_s
          id = normalized_order_id(data["id"])
          invalid! unless id
          order.update!(sendcloud_order_id: id)
          id
        end
      end
    rescue StripeOrderLock::Busy
      fail!(:busy, "Une opération est en cours. Reprenez cette même commande.")
    rescue KeyError, TypeError, NoMethodError
      invalid!
    end

    def status(order:, administrator:)
      authorize!(administrator)
      unavailable = { label: "Suivi indisponible", checked_at: Time.current }
      return unavailable unless order.sendcloud_order_id && order.sendcloud_integration_id
      parcel = linked_parcel(order)
      return { label: "Importée", note: "Aucun colis rattaché trouvé. Vérifiez Sendcloud si une étiquette a déjà été préparée.", checked_at: Time.current } if parcel.nil?
      code = parcel.dig("status", "code")
      label = STATUSES[code]
      return unavailable unless label
      if label == "Étiquette créée"
        documents = parcel["documents"]
        return unavailable unless parcel["announced_at"].present? && documents.is_a?(Array) && documents.any? { |doc| doc.is_a?(Hash) && (doc["document_type"] || doc["type"]) == "label" }
      end
      { label: label, code: code, checked_at: Time.current }
    rescue Preparation::Error, KeyError, TypeError, NoMethodError
      { label: "Suivi indisponible", checked_at: Time.current }
    end

    def linked_parcel(order)
      remote = @http.get("orders/#{order.sendcloud_order_id}").fetch("data")
      invalid! unless remote.is_a?(Hash) && normalized_order_id(remote["id"]) == order.sendcloud_order_id && remote["order_id"] == reference(order) &&
        remote["order_number"] == order.id.to_s && remote.dig("order_details", "integration", "id") == order.sendcloud_integration_id
      shipments = list!("shipments", integration_id: order.sendcloud_integration_id, order_number: remote.fetch("order_number"), page_size: 2)
      return if shipments.empty?
      invalid! unless shipments.one?
      shipment = shipments.sole
      invalid! unless shipment.is_a?(Hash) && shipment["order_number"] == remote["order_number"] && shipment["errors"] == []
      parcels = shipment["parcels"]
      invalid! unless parcels.is_a?(Array) && parcels.one? && parcels.sole.is_a?(Hash)
      parcel = parcels.sole
      invalid! unless positive_id?(parcel["id"])
      parcel
    rescue KeyError, TypeError, NoMethodError
      invalid!
    end

    private

    def reference(order)
      "svlrails:#{order.id}"
    end

    def positive_id?(value)
      value.is_a?(Integer) && value.positive? && value <= 9_223_372_036_854_775_807
    end

    # Real GET Orders responses return string IDs; creation can return integers.
    def normalized_order_id(value)
      value = value.to_i if value.is_a?(String) && value.match?(/\A[1-9]\d{0,18}\z/)
      value if positive_id?(value)
    end

    def authorize!(administrator)
      unless administrator.is_a?(User) && User.where(id: administrator.id, admin: true).where.not(confirmed_at: nil).exists?
        fail!(:forbidden, "Accès administrateur requis.")
      end
      fail!(:sql_transaction, "La transmission Sendcloud doit être effectuée hors transaction SQL.") if Order.connection.transaction_open?
    end

    def payable!(order)
      case self.class.import_block_reason(order)
      when :shipping_blocked
        fail!(:shipping_blocked, "L’expédition est bloquée. La transmission à Sendcloud est suspendue.")
      when :unpaid_order
        fail!(:unpaid_order, "La commande doit être payée, non annulée et sans incident financier bloquant.")
      end
    end

    def integration!
      integrations = list!("integrations")
      candidates = integrations.select { |entry| entry.is_a?(Hash) && entry["type"] == "api" && positive_id?(entry["id"]) }
      fail!(:not_configured, "L’intégration API Sendcloud de la boutique doit être identifiée sans ambiguïté.") unless candidates.one?
      candidates.sole.fetch("id")
    end

    def list!(path, **params)
      link = nil
      response = @http.get(path, params) { |value| link = value }
      invalid! unless response.is_a?(Hash) && response["data"].is_a?(Array) && response["data"].size <= 100 && response["data"].all? { |entry| entry.is_a?(Hash) } && link.nil?
      response.fetch("data")
    end

    def payload!(order, weight)
      selection = order.delivery_snapshot.fetch("selection")
      service = selection.fetch("service")
      mode = selection["mode"]
      fail!(:invalid_recipient, "Le mode de livraison doit être enregistré.") unless %w[relay home].include?(mode)
      unless service["service_code"].to_s.start_with?("mondial_relay:") &&
          (mode == "relay" ? %w[relay locker].include?(service["kind"]) :
            service["kind"] == "home" && service["service_code"].start_with?("mondial_relay:home_domestic,"))
        fail!(:incomplete_order, "La prestation Mondial Relay et le mode de livraison enregistrés sont incohérents.")
      end
      # Older orders stored the search address in the shipping fields.
      address = selection.fetch(selection["snapshot_version"] == "21L-selection-v2" ? "service" : "search_address")
      recipient = selection.fetch("recipient")
      request = Request.new(mode: selection["mode"], first_name: order.shipping_first_name, last_name: order.shipping_last_name,
        street: order.shipping_address, postcode: order.shipping_postcode, city: order.shipping_city,
        country_code: address.fetch("country_code"), phone: recipient["phone"])
      unless request.valid? && request.phone.present? && order.customer_email.to_s.match?(URI::MailTo::EMAIL_REGEXP)
        fail!(:invalid_recipient, "Complétez le mode de livraison, l’identité, l’adresse et les coordonnées enregistrées.")
      end
      if order.commercial_version.present?
        same_address = %w[street postcode city].all? { |field| address[field] == request.public_send(field) }
        same_recipient = %w[first_name last_name].all? { |field| recipient[field] == request.public_send(field) }
        unless same_address && same_recipient && order.delivery_snapshot["mode"] == mode &&
            (mode != "home" || order.delivery_snapshot["relay_reference"].nil?)
          fail!(:incomplete_order, "Les coordonnées doivent correspondre à la livraison historisée.")
        end
      end
      items = order.order_items.includes(:product).order(:id)
      fail!(:incomplete_order, "La commande ne contient aucun article.") if items.empty?
      measurement = {}
      # A commercial parcel was already fixed when delivery was selected. Prefer
      # that snapshot to catalogue changes; an explicit admin weight may increase it.
      recorded_parcel = order.delivery_snapshot.dig("parcel", "parcel")
      if recorded_parcel.is_a?(Hash)
        recorded_weight = recorded_parcel.dig("weight", "value").to_i
        dimensions = recorded_parcel["dimensions"]
        chosen_weight = weight.nil? ? recorded_weight : weight.to_i
        unless recorded_parcel.dig("weight", "unit") == "g" && dimensions.is_a?(Hash) && dimensions["unit"] == "cm" &&
            %w[length width height].all? { |field| dimensions[field].to_s.match?(/\A[1-9]\d{0,6}\z/) } &&
            recorded_weight.positive? && chosen_weight >= recorded_weight &&
            (weight.nil? || weight.to_s.match?(/\A[1-9]\d{0,6}\z/))
          fail!(:invalid_parcel_weight, "Le poids corrigé ne peut pas être inférieur au colis historisé.")
        end
        measurement = { "weight" => { "value" => chosen_weight, "unit" => "g" },
          "dimension" => dimensions.slice("length", "width", "height")
            .transform_values(&:to_i).merge("unit" => "cm") }
      else
        packaging = PackagingSelector.load.for_order_items(items)
        preparation = SendcloudParcelPreparation.new.call(selection: packaging, weight_grams: weight)
        measurement["weight"] = { "value" => preparation["weight_grams"], "unit" => "g" } if preparation["weight_grams"]
        dimensions = packaging.dig("profile", "exterior_dimensions_mm")
        if dimensions.is_a?(Array) && dimensions.size == 3 && dimensions.all? { |value| value.is_a?(Integer) && value.positive? }
          measurement["dimension"] = %w[length width height].zip(dimensions.map { |value| value / 10.0 }).to_h.merge("unit" => "cm")
        end
      end
      money = ->(cents) { { "value" => cents / 100.0, "currency" => "EUR" } }
      body = { "order_id" => reference(order), "order_number" => order.id.to_s,
        "order_details" => { "status" => { "code" => order.status }, "order_created_at" => order.created_at.utc.iso8601,
          "order_items" => items.map { |item| { "name" => item.display_product_name, "sku" => item.product_sku.presence || item.product.sku,
            "quantity" => item.quantity, "unit_price" => money.call(item.unit_price_cents), "total_price" => money.call(item.unit_price_cents * item.quantity - item.discount_cents.to_i) } } },
        "payment_details" => { "total_price" => money.call(order.total_cents), "status" => { "code" => "paid" } },
        "customer_details" => { "name" => "#{request.first_name} #{request.last_name}", "email" => order.customer_email, "phone_number" => request.phone },
        "shipping_address" => { "name" => "#{request.first_name} #{request.last_name}", "address_line_1" => request.street, "postal_code" => request.postcode,
          "city" => request.city, "country_code" => request.country_code, "email" => order.customer_email, "phone_number" => request.phone },
        "shipping_details" => { "is_local_pickup" => false, "delivery_indicator" => selection["mode"] == "home" ? "Mondial Relay Domicile" : "Mondial Relay #{service['kind'] == 'locker' ? 'Locker' : 'Point Relais'}" } }
      body["shipping_details"]["measurement"] = measurement if measurement.any?
      if selection["mode"] == "relay"
        point = service["reference"]
        fail!(:incomplete_order, "La référence exacte du Point Relais et le téléphone doivent être enregistrés.") unless point.is_a?(String) && point.match?(/\A[A-Za-z0-9][A-Za-z0-9_.-]{0,79}\z/) && request.phone.present?
        body["service_point_details"] = { "id" => point }
      end
      body
    end

    def invalid!
      fail!(:invalid_response, "Les données Sendcloud sont incomplètes ou ambiguës. Reprenez cette commande ou vérifiez Sendcloud.")
    end

    def fail!(code, message)
      raise Preparation::Error.new(message, code: code), cause: nil
    end
  end
end
