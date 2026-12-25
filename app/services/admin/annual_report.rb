require "csv"

module Admin
  class AnnualReport
    ZONE = ActiveSupport::TimeZone["Europe/Paris"]
    RAILS_CUTOVER = ZONE.local(2026, 12, 12).freeze
    EXCEPTION_TYPES = {
      "payment_failure_refund" => "Paiement échoué après inscription au solde",
      "payment_reversal" => "Paiement annulé ou contrepassé",
      "refund_failure" => "Remboursement échoué"
    }.freeze
    METRICS = {
      orders: "Commandes payées", ht: "CA HT avant remboursements", ttc: "CA TTC avant remboursements",
      tax: "TVA collectée avant remboursements", shipping: "Port facturé TTC", refunds: "Remboursements TTC",
      net: "Encaissements après remboursements"
    }.freeze
    COLUMNS = %w[date_effective type_operation reference_commande montant_ht_eur tva_eur montant_ttc_eur port_facture_eur payment_intent charge remboursement transaction_stripe observation].freeze

    attr_reader :year, :operations, :warnings, :generated_at, :period

    def initialize(year:, source: StripeReportTransactions.new)
      @year = year
      @period = ZONE.local(year)...ZONE.local(year + 1)
      @generated_at = Time.current
      @operations = []
      @warnings = []
      @available = true
      load_operations(source)
    end

    def totals(month = nil)
      return METRICS.keys.index_with { nil } unless @available

      rows = operations.select { |row| month.nil? || row[:date].month == month }
      payments = rows.select { |row| row[:type] == "Encaissement" }
      refunds = rows.select { |row| row[:type] == "Remboursement" }
      gross = payments.sum { |row| row[:ttc] }
      refunded = -refunds.sum { |row| row[:ttc] }
      { orders: payments.size, ht: sum_known(payments, :ht), ttc: gross, tax: sum_known(payments, :tax),
        shipping: sum_known(payments, :shipping), refunds: refunded, net: gross - refunded }
    end

    def csv
      CSV.generate("\uFEFF", col_sep: ";", row_sep: "\r\n") do |file|
        file << COLUMNS
        operations.each do |row|
          notes = [ "Périmètre commandes Rails uniquement. Commissions et virements exclus.", row[:note], *warnings ].compact.uniq.join(" ")
          references = [ row[:intent], row[:charge], row[:refund], row[:transaction], notes ].map { |value| CsvExport.text(value) }
          file << [ row[:date].iso8601, row[:type], row[:order_id],
            CsvExport.money(row[:ht]), CsvExport.money(row[:tax]), CsvExport.money(row[:ttc]), CsvExport.money(row[:shipping]),
            *references ]
        end
      end
    end

    def available?
      @available
    end

    private

    def load_operations(source)
      orders = Order.verified_sales.select(:id, :paid_at, :stripe_payment_intent_id, :total_cents, :shipping_cents, :tax_breakdown).to_a
      by_intent = orders.select { |order| order.stripe_payment_intent_id.present? }.group_by(&:stripe_payment_intent_id)
      sandbox_intents = Order.where(id: StripeSandboxRun.select(:order_id)).where.not(stripe_payment_intent_id: nil).pluck(:stripe_payment_intent_id)
      seen = {}
      transactions = source.call(period)
      transactions.each do |transaction|
        next if seen[transaction.fetch("id")]
        seen[transaction.fetch("id")] = true
        data = transaction.fetch("source")
        next if data["livemode"] == false || sandbox_intents.include?(data["payment_intent"])
        date = Time.at(transaction.fetch("created")).in_time_zone(ZONE)
        intent = data["payment_intent"]
        matches = by_intent.fetch(intent, [])
        unresolved_refund = transaction["type"] == "refund_status" && matches.one? &&
          %w[pending requires_action succeeded].include?(transaction["status"]) && date < period.end
        next unless period.cover?(date) || unresolved_refund
        refund = %w[refund payment_refund].include?(transaction["type"])
        alert = exceptional_operation(transaction, data)
        if alert
          order_ids = matches.map(&:id)
          if order_ids.empty? && intent.present?
            order_ids = Order.commercial_sales.where(stripe_payment_intent_id: intent).pluck(:id)
          end
          if order_ids.one?
            warnings << "Commande #{order_ids.first} — #{alert} (#{data['id']}), opération exclue des totaux."
          elsif date >= RAILS_CUTOVER
            warnings << "Opération Stripe #{data['id']} non rapprochée d’une commande Rails unique, exclue des totaux."
          end
          next
        end
        next if matches.empty? && date < RAILS_CUTOVER
        if refund && data["status"] != "succeeded"
          warnings << "Remboursement #{data['id']} exclu des totaux, statut #{data['status'].presence || 'indisponible'}."
          next
        end
        unless matches.one?
          warnings << "Opération Stripe #{data['id']} non rapprochée d’une commande payée unique, exclue des totaux."
          next
        end
        order = matches.first
        amount = transaction.fetch("amount")
        unless transaction["currency"] == "eur" && data["currency"] == "eur" && amount.is_a?(Integer) &&
            (refund ? amount < 0 && -amount <= order.total_cents : amount == order.total_cents && data["paid"] == true && data["captured"] == true)
          warnings << "Montant, devise ou paiement incohérent pour la commande #{order.id}, opération exclue."
          next
        end
        ht, tax = historical_tax(order)
        shipping = order.shipping_cents
        note = nil
        if refund
          if -amount == order.total_cents
            ht, tax, shipping = [ ht, tax, shipping ].map { |value| -value if value }
          else
            ht = tax = shipping = nil
            note = "Remboursement partiel, ventilation HT, TVA et port indisponible."
          end
        end
        note ||= "Ventilation HT et TVA historique indisponible." if ht.nil?
        warnings << "Commande #{order.id} — #{note}" if note
        operations << { date: date, type: refund ? "Remboursement" : "Encaissement", order_id: order.id,
          ht: ht, tax: tax, ttc: amount, shipping: shipping, intent: data["payment_intent"],
          charge: refund ? data["charge"] : data["id"], refund: refund ? data["id"] : nil,
          transaction: transaction["id"], note: note }
      end
      recorded = operations.select { |row| row[:type] == "Encaissement" }.pluck(:order_id)
      missing = orders.count { |order| period.cover?(order.paid_at) && !recorded.include?(order.id) }
      warnings << "#{missing} commande(s) enregistrée(s) payée(s) dans Rails cette année sans encaissement Stripe rapproché sur la période. Dates et paiements à vérifier." if missing.positive?
      operations.sort_by! { |row| [ row[:date], row[:transaction] ] }
      warnings.uniq!
    rescue StripeReportTransactions::Unavailable
      @available = false
      operations.clear
      warnings.replace([ "Données Stripe indisponibles. Vérifier la clé dédiée STRIPE_REPORT_SECRET_KEY, ses permissions de lecture et la connexion. Les totaux ne peuvent pas être établis." ])
    end

    def exceptional_operation(transaction, data)
      if data["object"] == "dispute" || StripeReportTransactions::DISPUTE_CATEGORIES.include?(transaction["reporting_category"])
        return "Mouvement de litige Stripe"
      end
      return "Remboursement échoué ou annulé (#{data['status']})" if %w[refund payment_refund].include?(transaction["type"]) &&
        %w[failed canceled].include?(data["status"])

      transaction["alert"] || EXCEPTION_TYPES[transaction["type"]] || EXCEPTION_TYPES[transaction["reporting_category"]]
    end

    def historical_tax(order)
      groups = order.tax_breakdown
      return unless groups.is_a?(Array) && groups.any?
      valid = groups.all? do |group|
        group.is_a?(Hash) && %w[net_cents total_excl_tax_cents tax_cents].all? { |key| group[key].is_a?(Integer) && group[key] >= 0 } &&
          group["net_cents"] == group["total_excl_tax_cents"] + group["tax_cents"]
      end
      return unless valid && groups.sum { |group| group["net_cents"] } == order.total_cents

      [ groups.sum { |group| group["total_excl_tax_cents"] }, groups.sum { |group| group["tax_cents"] } ]
    end

    def sum_known(rows, key)
      return if rows.any? { |row| row[key].nil? }

      rows.sum { |row| row[key] }
    end
  end
end
