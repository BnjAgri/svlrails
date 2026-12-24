class TransactionalMailerPreview < ActionMailer::Preview
  def confirmation_compte
    CustomerMailer.confirmation_instructions(customer, "confirmation-fictive")
  end

  def confirmation_nouvelle_adresse
    user = customer
    user.unconfirmed_email = "camille.nouvelle@example.test"
    CustomerMailer.confirmation_instructions(user, "reconfirmation-fictive", to: user.unconfirmed_email)
  end

  def reinitialisation
    CustomerMailer.reset_password_instructions(customer, "reinitialisation-fictive")
  end

  def commande_payee
    preview_order(:order_paid, :paid, commercial: true)
  end

  def commande_expediee
    preview_order(:order_sent, :sent)
  end

  def expedition_sendcloud
    preview_order(:commercial_order_sent, :sent, "Mondial Relay", "Locker", "FICTIF123",
      "https://tracking.sendcloud.sc/forward?code=FICTIF123")
  end

  def commande_terminee
    preview_order(:order_done, :done)
  end

  def commande_annulee
    preview_order(:order_cancelled, :cancelled)
  end

  def commande_en_attente_historique
    preview_order(:order_created, :pending)
  end

  def retractation
    withdrawal = WithdrawalRequest.new(name: "Camille Exemple", email: "camille@example.test",
      submitted_at: Time.utc(2026, 12, 24, 10), purchase_details: "Commande fictive de spiruline, un sachet de 100 g.")
    OrderMailer.withdrawal_received(withdrawal)
  end

  private

  def customer
    User.new(email: "camille@example.test", first_name: "Camille", last_name: "Exemple")
  end

  def preview_order(notification, status, *arguments, commercial: false)
    message = nil
    Order.transaction(requires_new: true) do
      attributes = {
        customer_email: "camille@example.test", shipping_first_name: "Camille", shipping_last_name: "Exemple",
        shipping_address: "1 rue Fictive", shipping_postcode: "84000", shipping_city: "Ville Exemple",
        status: status, subtotal_cents: 1750, shipping_cents: 590, total_cents: 2340,
        delivery_snapshot: { "mode" => "home" }
      }
      if commercial
        attributes.merge!(paid_at: Time.utc(2026, 12, 24, 10), currency: "EUR", commercial_version: "apercu",
          pricing_policy_version: "apercu", quote_digest: "0" * 64, fiscal_snapshot: { "version" => "apercu" },
          delivery_snapshot: { "mode" => "home", "policy_version" => "apercu", "net_cents" => 590 },
          tax_breakdown: [ { "net_cents" => 2340, "total_excl_tax_cents" => 2218, "tax_cents" => 122 } ],
          **SalesTerms.order_attributes(SalesTerms::VERSION))
      end
      order = Order.create!(attributes)
      product = Product.create!(name: "Spiruline en paillettes, sachet 100 g",
        slug: "apercu-#{SecureRandom.hex(6)}", price_cents: 1750)
      order.order_items.create!(product: product, quantity: 1, unit_price_cents: 1750)
      message = OrderMailer.public_send(notification, order, *arguments).message
      raise ActiveRecord::Rollback
    end
    message
  end
end
