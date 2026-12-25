module AnnualReportData
  def report_order(status: :paid, total: 1055, shipping: 0, tax: 55, paid_at: Time.utc(2026, 12, 20), intent: "pi_annual", historical: true, groups: nil)
    order = Order.create!(customer_email: "annual@example.test", shipping_first_name: "Camille", shipping_last_name: "Exemple",
      shipping_address: "1 rue Fictive", shipping_postcode: "84000", shipping_city: "Ville Exemple",
      status: status, paid_at: paid_at, subtotal_cents: total + 100 - shipping, discount_cents: 100,
      shipping_cents: shipping, total_cents: total, stripe_payment_intent_id: intent,
      tax_breakdown: groups || (historical ? [ { "net_cents" => total, "total_excl_tax_cents" => total - tax, "tax_cents" => tax } ] : nil))
    order
  end

  def movement(order, date: Time.utc(2026, 12, 20), refund: nil, status: "succeeded", id: nil)
    id ||= refund ? "re_#{order.id}" : "ch_#{order.id}"
    { "id" => "txn_#{id}", "created" => date.to_i, "type" => refund ? "refund" : "charge",
      "amount" => refund ? -refund : order.total_cents, "currency" => "eur",
      "source" => { "id" => id, "payment_intent" => order.stripe_payment_intent_id,
        "charge" => "ch_#{order.id}", "status" => status, "paid" => true, "captured" => true,
        "livemode" => true, "currency" => "eur" } }
  end

  def report_source(transactions)
    ->(_period) { transactions }
  end
end
