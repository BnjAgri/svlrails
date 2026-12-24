module Delivery
  class SendcloudWebhook
    class ShipmentNotReady < StandardError; end

    MAX_BYTES = 256 * 1024
    TRANSIT_MESSAGES = [
      "shipment picked up by driver", "en route to sorting center", "en route to sorting centre",
      "en route to sorting", "sorted", "not sorted", "being sorted", "parcel en route",
      "driver en route", "at customs", "at sorting centre"
    ].freeze
    DELIVERY_MODES = { "home" => "À domicile", "relay" => "Point Relais", "locker" => "Locker" }.freeze

    def self.call(env)
      secret = ENV["SENDCLOUD_WEBHOOK_SIGNATURE_KEY"]
      since = activation_time
      return [ 503, {}, [] ] if secret.blank? || since.nil?

      raw = env.fetch("rack.input").read(MAX_BYTES + 1).to_s
      return [ 413, {}, [] ] if raw.bytesize > MAX_BYTES

      signature = OpenSSL::HMAC.hexdigest("SHA256", secret, raw)
      unless ActiveSupport::SecurityUtils.secure_compare(signature, env["HTTP_SENDCLOUD_SIGNATURE"].to_s)
        return [ 401, {}, [] ]
      end

      new(since).process(JSON.parse(raw, max_nesting: 40))
      [ 204, {}, [] ]
    rescue JSON::ParserError
      [ 400, {}, [] ]
    rescue ShipmentNotReady, Preparation::Error, Timeout::Error, ActiveRecord::ActiveRecordError, ActiveJob::EnqueueError,
        SolidQueue::Job::EnqueueError
      Rails.logger.warn("Sendcloud shipment webhook could not complete")
      [ 503, {}, [] ]
    end

    def self.activation_time
      Time.iso8601(ENV["SENDCLOUD_SHIPPING_FROM"].to_s)
    rescue ArgumentError
      nil
    end
    private_class_method :activation_time

    def initialize(since)
      @since = since
    end

    def process(event)
      return unless event.is_a?(Hash) && event["action"] == "parcel_status_changed"

      parcel = event["parcel"]
      timestamp = event["carrier_status_change_timestamp"]
      return unless timestamp.is_a?(Integer) && timestamp.between?((@since.to_r * 1000).ceil, (Time.current.to_r * 1000).floor)
      return unless parcel.is_a?(Hash) && parcel["is_return"] == false && parcel["id"].is_a?(Integer) && parcel["id"].positive?

      status = parcel["status"]
      return unless status.is_a?(Hash) && TRANSIT_MESSAGES.include?(status["message"].to_s.downcase)
      return unless parcel["order_number"].is_a?(String) && parcel["order_number"].match?(/\A[1-9]\d{0,18}\z/)

      carrier = parcel["carrier"]
      return unless carrier.is_a?(Hash) && carrier["name"].is_a?(String) &&
        carrier["name"].match?(/\A[[:alnum:]][[:alnum:] .&'()-]{0,79}\z/)

      order = Order.find_by(id: parcel["order_number"])
      shipped_at = Time.at(Rational(timestamp, 1000)).utc
      return unless order && eligible?(order, shipped_at)

      linked = Timeout.timeout(8) { SendcloudOrders.build.linked_parcel(order) }
      raise ShipmentNotReady unless linked
      return unless linked["id"] == parcel["id"]

      code = linked.dig("status", "code")
      if !SendcloudOrders::STATUSES.key?(code) || SendcloudOrders::STATUSES[code] == "Étiquette créée"
        raise ShipmentNotReady
      end
      return unless SendcloudOrders::TRANSIT_CODES.include?(code)

      number = linked["tracking_number"]
      url = linked["tracking_url"]
      raise ShipmentNotReady if number.blank? || url.blank?
      return unless number.is_a?(String) && number.match?(/\A[A-Za-z0-9-]{1,80}\z/) && tracking_url?(url)
      raise ShipmentNotReady if parcel["tracking_number"].present? && number != parcel["tracking_number"]

      order.with_lock do
        next unless eligible?(order, shipped_at)

        mode = DELIVERY_MODES[order.delivery_snapshot.dig("selection", "service", "kind")]
        next unless mode

        order.update!(status: :sent, sent_at: shipped_at)
        job = OrderMailer.commercial_order_sent(order, carrier.fetch("name"), mode, number, url).deliver_later
        raise ActiveJob::EnqueueError, "Shipment notification was not queued" unless job
      end
    end

    private

    def eligible?(order, shipped_at)
      order.paid? && order.sent_at.nil? && order.paid_at && shipped_at >= order.paid_at &&
        order.commercial_version.present? && order.sendcloud_order_id && order.sendcloud_integration_id &&
        !order.stripe_sandbox_run && SendcloudOrders.importable?(order)
    end

    def tracking_url?(url)
      return false unless url.is_a?(String) && url.bytesize <= 2048

      uri = URI.parse(url)
      uri.is_a?(URI::HTTPS) && uri.port == 443 && uri.userinfo.nil? &&
        uri.host.to_s.downcase.match?(/\Atracking(?:\.[a-z0-9-]+)*\.sendcloud\.(?:sc|com)\z/)
    rescue URI::InvalidURIError
      false
    end
  end
end
