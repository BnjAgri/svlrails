require "test_helper"
require "minitest/mock"

class OrderMailerTest < ActionMailer::TestCase
  setup do
    @order = orders(:guest)
    product = Product.create!(name: "Mail sample", slug: "mail-sample", price_cents: 9999)
    @order.order_items.create!(product: product, quantity: 2, unit_price_cents: 1250)
    @order.update!(subtotal_cents: 2500, total_cents: 2500)
    @config = Rails.application.config.x.order_email
    @previous_admin, @previous_from = @config.admin_email, @config.from
    @config.admin_email = "admin@example.test"
    @config.from = "shop@example.test"
  end

  teardown do
    @config.admin_email, @config.from = @previous_admin, @previous_from
  end

  test "all customer emails use the order recipient and include reference total and event message" do
    @order.update!(status: :paid, paid_at: Time.current)
    {
      order_created: "en attente de paiement", order_paid: "Votre paiement a été confirmé",
      order_sent: "a été expédiée", order_done: "est terminée", order_cancelled: "a été annulée"
    }.each do |method, message|
      email = OrderMailer.public_send(method, @order)
      assert_equal [ @order.customer_email ], email.to
      assert_equal [ "shop@example.test" ], email.from
      assert_equal [ "shop@example.test" ], email.reply_to
      assert_includes email.subject, "Commande n°#{@order.id}"
      body = email.text_part&.body&.decoded || email.body.decoded
      assert_includes body, "Commande n°#{@order.id}"
      assert_includes body, "25,00 €"
      assert_includes body, message
      if %i[order_paid order_done order_cancelled].include?(method)
        assert_includes email.html_part.body.decoded, message
        assert_includes email.html_part.body.decoded, "25,00 €"
        logo = email.attachments.sole
        assert logo.inline?
        assert_equal "image/png", logo.mime_type
        assert_equal File.binread(Rails.root.join("app/assets/images/legacy/Logo_footer.png")), logo.decoded.b
        assert_includes email.html_part.body.decoded, "src=\"#{logo.url}\""
      end
    end
  end

  test "created email includes stored item prices address and current status" do
    body = OrderMailer.order_created(@order).body.decoded
    assert_includes body, "Mail sample : 2 × 12,50 € TTC"
    assert_includes body, "Total de la ligne après remise : 25,00 €"
    assert_includes body, "État actuel : En attente de paiement"
    [ @order.shipping_first_name, @order.shipping_last_name, @order.shipping_address,
      @order.shipping_postcode, @order.shipping_city ].each { |value| assert_includes body, value }
    assert_not_includes body, "99,99"
  end

  test "paid customer email links to withdrawal in both formats and attaches the accepted terms" do
    order = @order.dup
    order.update!(status: :paid, paid_at: Time.current, **SalesTerms.order_attributes(SalesTerms::VERSION))
    expected_url = "https://boutique.example.test/retractation"

    OrderMailer.stub(:default_url_options, { host: "boutique.example.test", protocol: "https" }) do
      email = OrderMailer.order_paid(order)
      assert_includes email.html_part.body.decoded, "href=\"#{expected_url}\">Exercer votre droit de rétractation</a>"
      assert_includes email.text_part.body.decoded, "Pour exercer votre droit de rétractation : #{expected_url}"
      links = Nokogiri::HTML(email.html_part.body.decoded).css("a")
      claim_url = links.find { |link| link.text == "Ajouter cette commande à votre historique" }.[]("href")
      token = Rack::Utils.parse_query(URI.parse(claim_url).query).fetch("claim_token")
      assert_equal order, Order.find_signed!(token, purpose: :guest_order_claim)
      assert_includes email.text_part.body.decoded, claim_url
      attachment = email.attachments.reject(&:inline?).sole
      assert_equal "cgv-#{order.terms_version}.txt", attachment.filename
      assert_equal order.terms_text, attachment.decoded
    end
  end

  test "paid customer email keeps the previous terms for an order accepted under v5" do
    version = "b10-e2-2026-11-18-v5"
    text = "Conditions générales de vente — version #{version}\n\n#{Rails.root.join("config/sales_terms/#{version}.txt").read}"
    order = @order.dup
    order.update!(status: :paid, paid_at: Time.current, terms_accepted_at: 1.day.ago,
      terms_version: version, terms_text: text, delivery_commitment: SalesTerms::DELIVERY_COMMITMENT)

    attachment = OrderMailer.order_paid(order.reload).attachments.reject(&:inline?).sole
    assert_equal "cgv-#{version}.txt", attachment.filename
    assert_equal text, attachment.decoded
  end

  test "admin notifications use configured recipient and include customer reference and total" do
    @order.update!(status: :paid, paid_at: Time.current)
    { new_order: "en attente de paiement", admin_order_paid: "Le paiement de cette commande a été confirmé" }.each do |method, message|
      email = OrderMailer.public_send(method, @order)
      assert_equal [ "admin@example.test" ], email.to
      assert_equal "text/plain", email.mime_type
      assert_nil email.html_part
      assert_empty email.attachments
      assert_includes email.body.decoded, message
      assert_includes email.body.decoded, @order.customer_email
      assert_includes email.body.decoded, "Commande n°#{@order.id}"
      assert_includes email.body.decoded, "25,00 €"
    end
  end

  test "queued delivery renders and delivers through the test transport" do
    assert_emails 2 do
      perform_enqueued_jobs do
        OrderMailer.order_created(@order).deliver_later
        OrderMailer.new_order(@order).deliver_later
      end
    end
  end

  test "missing admin configuration fails visibly instead of silently dropping mail" do
    @config.admin_email = nil
    assert_raises(ArgumentError) { OrderMailer.new_order(@order).message }
  end

  test "missing sender configuration fails visibly" do
    @config.from = nil
    error = assert_raises(ArgumentError) { OrderMailer.order_created(@order).message }
    assert_includes error.message, "MAILER_FROM"
  end

  test "payment incident email is administrative and includes reconciliation identifiers" do
    @order.update!(status: :cancelled)
    incident = @order.stripe_payment_incidents.create!(stripe_event_id: "evt_review", event_type: "checkout.session.completed",
      checkout_session_id: "cs_review", payment_intent_id: "pi_review", amount_cents: 2500, currency: "eur")
    email = OrderMailer.payment_review_required(incident)
    assert_equal [ "admin@example.test" ], email.to
    %w[evt_review cs_review pi_review Annulée].each { |value| assert_includes email.body.decoded, value }
    assert_includes email.body.decoded, "25,00 €"
    assert_includes email.body.decoded, "N’expédiez pas cette commande"
  end

  test "all notifications use historical names after product rename and deactivation" do
    @order.update!(status: :paid, paid_at: Time.current)
    item = @order.order_items.sole
    original = @order.attributes
    item.product.update!(name: "Changed product", active: false, price_cents: 100)
    %i[order_created order_paid order_sent order_done order_cancelled new_order admin_order_paid].each do |method|
      email = OrderMailer.public_send(method, @order)
      body = email.text_part&.body&.decoded || email.body.decoded
      assert_includes body, "Mail sample : 2 × 12,50 € TTC"
      assert_not_includes body, "Changed product"
    end
    assert_equal original, @order.reload.attributes
  end

  test "legacy notifications explicitly label the current catalogue name without backfill" do
    item = @order.order_items.sole
    OrderItem.where(id: item.id).update_all(product_name: nil)
    body = OrderMailer.order_created(@order).body.decoded
    assert_includes body, "Mail sample (nom actuel du catalogue ; désignation historique non enregistrée)"
    assert_includes body, "2 × 12,50 € TTC"
    assert_nil item.reload.product_name
  end

  test "unconfirmed or disputed payment cannot produce a success email" do
    [ :order_paid, :admin_order_paid ].each do |notification|
      assert_raises(ArgumentError) { OrderMailer.public_send(notification, @order).message }
    end
    body = OrderMailer.order_created(@order).body.decoded
    assert_includes body, "Ce message ne confirme pas un encaissement"
    assert_not_includes body, "Total TTC encaissé"
    @order.update!(status: :paid, paid_at: Time.current)
    @order.stripe_payment_incidents.create!(stripe_event_id: "evt_disputed", event_type: "checkout.session.completed",
      checkout_session_id: "cs_disputed", amount_cents: 2500, currency: "eur")
    assert_raises(ArgumentError) { OrderMailer.order_paid(@order).message }
    assert_raises(ArgumentError) { OrderMailer.admin_order_paid(@order).message }
  end
end
