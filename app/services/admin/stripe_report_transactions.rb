module Admin
  class StripeReportTransactions
    class Unavailable < StandardError; end

    PAYMENT_TYPES = %w[charge payment refund payment_refund payment_failure_refund payment_reversal refund_failure].freeze
    DISPUTE_CATEGORIES = %w[dispute dispute_reversal].freeze

    def initialize(client: nil)
      @client = client
    end

    def call(period)
      client = @client || report_client
      transactions = []
      options = { stripe_version: ENV["STRIPE_API_VERSION"].presence || Stripe.api_version }
      client.v1.balance_transactions.list({
        created: { gte: period.begin.to_i, lt: period.end.to_i },
        limit: 100
      }, options).auto_paging_each do |transaction|
        source_id = transaction.source
        category = transaction[:reporting_category]
        next unless PAYMENT_TYPES.include?(transaction.type) || (DISPUTE_CATEGORIES + %w[refund_failure]).include?(category) ||
          source_id.to_s.start_with?("dp_", "du_")

        source = retrieve_source(client, source_id, options)
        # Keep only financial fields in the report.
        fields = source.to_h.stringify_keys.slice("id", "object", "payment_intent", "status", "paid", "captured", "livemode", "amount", "currency", "charge")
        transactions << transaction.to_h.stringify_keys.slice("id", "created", "type", "amount", "currency", "reporting_category").merge("source" => fields)
      end
      client.v1.refunds.list({ created: { lt: period.end.to_i }, limit: 100 }, options).auto_paging_each do |refund|
        message = case refund.status
        when "pending", "requires_action" then "Remboursement en attente"
        when "failed", "canceled" then "Remboursement échoué ou annulé (#{refund.status})"
        when "succeeded"
          "Remboursement réussi sans mouvement de solde disponible" if refund.balance_transaction.nil?
        end
        next unless message

        transactions << { "id" => refund.id, "created" => refund.created, "type" => "refund_status", "alert" => message, "status" => refund.status,
          "source" => { "id" => refund.id, "payment_intent" => refund.payment_intent } }
      end
      transactions
    rescue Stripe::StripeError, Timeout::Error
      raise Unavailable
    end

    private

    def retrieve_source(client, id, options)
      resource = case id
      when /\A(?:ch|py)_/ then client.v1.charges
      when /\A(?:re|pyr)_/ then client.v1.refunds
      when /\A(?:dp|du)_/ then client.v1.disputes
      else raise Unavailable
      end
      resource.retrieve(id, {}, options)
    end

    def report_client
      key = ENV["STRIPE_REPORT_SECRET_KEY"]
      raise Unavailable if Rails.env.test? || !key.to_s.match?(/\Ark_live_[A-Za-z0-9]+\z/)

      Stripe::StripeClient.new(key)
    end
  end
end
