require "test_helper"
require "minitest/mock"
require_relative "../support/commercial_checkout_helpers"

class CommercialOrderMailerTest < ActiveSupport::TestCase
  include CommercialCheckoutHelpers
  self.use_transactional_tests = false

  setup do
    setup_commercial_checkout
    @config = Rails.application.config.x.order_email
    @previous_admin, @previous_from = @config.admin_email, @config.from
    @config.admin_email = @config.from = "spirulineventoux@gmail.com"
    @previous_transport = OrderMailer.delivery_method
  end

  teardown do
    OrderMailer.delivery_method = @previous_transport
    @config.admin_email, @config.from = @previous_admin, @previous_from
    @queue_process&.destroy!
    cleanup_commercial_checkout
  end

  test "paid confirmation uses frozen discounted amounts delivery and contact details" do
    historical_configuration = CommercialPolicy.load.configuration.deep_dup
    historical_configuration["version"] = "22E1-v1-draft"
    historical_configuration["delivery"]["relay"]["customer_price_cents"] = 390
    historical_configuration["delivery"]["home"]["customer_price_cents"] = 890
    @preparation.stub(:policy, CommercialPolicy.new(historical_configuration)) { pay_order(promotion: true) }
    original = @order.reload.attributes
    sku = @product.sku
    @product.update!(name: "Autre nom catalogue", sku: "CHANGED-#{SecureRandom.hex(4)}", price_cents: 9900, active: false)
    email = OrderMailer.order_paid(@order)
    assert_equal [ "guest@example.test" ], email.to
    assert_equal [ "spirulineventoux@gmail.com" ], email.from
    assert_equal [ "spirulineventoux@gmail.com" ], email.reply_to
    assert_equal "Votre commande est confirmée — Commande n°#{@order.id}", email.subject
    body = email.text_part.body.decoded
    [ "Produit fictif 21O-A", sku, "2 × 17,50 € TTC", "34,00 €", "35,00 €", "−1,00 €", @promotion.code,
      "Frais de livraison TTC : 3,90 €", "Total TTC encaissé : 37,90 €", "Point Relais / Locker",
      "000042", "Relais fictif de test", "2 place Fictive", "0600000000",
      "Nous allons préparer votre commande", "spirulineventoux@gmail.com" ].each { |value| assert_includes body, value }
    refute_includes body, "Autre nom catalogue"
    refute_includes body, "99,00 €"
    refute_includes body, "1 rue Fictive"
    assert_equal 1, body.scan("2 place Fictive").size
    html = email.html_part.body.decoded
    [ "2 × 17,50 € TTC", "−1,00 €", @promotion.code, "Frais de livraison TTC : 3,90 €", "Total TTC encaissé : 37,90 €",
      "Relais fictif de test", "000042", "2 place Fictive" ].each { |value| assert_includes html, value }
    assert_equal original, @order.reload.attributes
    admin = OrderMailer.admin_order_paid(@order)
    assert_equal [ "spirulineventoux@gmail.com" ], admin.to
    assert_equal "Nouvelle commande payée à préparer — Commande n°#{@order.id}", admin.subject
    assert_equal "text/plain", admin.mime_type
    assert_includes admin.body.decoded, "Total TTC encaissé : 37,90 €"
    assert_includes admin.body.decoded, "Relais fictif de test"
    assert_includes admin.body.decoded, "0600000000"
    assert_equal 1, admin.body.decoded.scan("2 place Fictive").size
  end

  test "free delivery is read from the recorded command even after catalogue changes" do
    @product.update!(price_cents: 3950)
    pay_order
    @product.update!(price_cents: 100)
    email = OrderMailer.order_paid(@order)
    body = email.text_part.body.decoded
    assert_includes body, "Frais de livraison TTC : Offerts (0,00 €)"
    assert_includes body, "Total TTC encaissé : 79,00 €"
    assert_includes email.html_part.body.decoded, "Frais de livraison TTC : Offerts"
  end

  test "home content uses the existing simulated delivery contract without enabling the public flow" do
    @request = Delivery::Request.new(DeliveryFakes.attributes.merge(mode: "home"))
    pay_order
    email = OrderMailer.order_paid(@order)
    body = email.text_part.body.decoded
    assert_includes body, "Livraison : À domicile"
    assert_includes body, "Adresse de livraison :"
    assert_includes body, "1 rue Fictive"
    assert_includes body, "Frais de livraison TTC : 5,90 €"
    assert_includes body, "Total TTC encaissé : 40,90 €"
    refute_includes body, "Point choisi"
    refute_includes body, "Point Relais / Locker"
    html = email.html_part.body.decoded
    [ "À domicile", "1 rue Fictive", "Frais de livraison TTC : 5,90 €", "Total TTC encaissé : 40,90 €" ].each do |value|
      assert_includes html, value
    end
    refute_includes html, "Référence du point"
    assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckoutAccess.public! }
  end

  test "unpaid completion sends no success notification and verified event replay sends no duplicates" do
    @order = quote_and_create
    checkout.pay!
    assert_no_difference "SolidQueue::Job.count" do
      webhook(paid_event(payment_status: "unpaid"))
    end
    assert @order.reload.pending?
    assert_raises(ArgumentError) { OrderMailer.order_paid(@order).message }
    assert_difference "SolidQueue::Job.count", 2 do
      webhook
    end
    original = @order.reload.attributes
    assert_no_difference "SolidQueue::Job.count" do
      webhook
      webhook(paid_event.merge("id" => "evt_other_same_payment"))
    end
    assert_equal original, @order.reload.attributes
  end

  test "SMTP failure is retained without altering payment or leaking replies and can be retried manually" do
    pay_order(promotion: true)
    original = @order.reload.attributes
    reservation = @order.promotion_reservation.attributes
    job = SolidQueue::Job.where.not(id: @initial_jobs).find do |candidate|
      candidate.arguments.dig("arguments", 1) == "order_paid"
    end
    assert job
    OrderMailer.add_delivery_method :order_smtp, OrderSmtpDelivery
    OrderMailer.delivery_method = :order_smtp
    @queue_process = SolidQueue::Process.create!(kind: "Worker", name: "mail-test-#{SecureRandom.hex(4)}",
      pid: Process.pid, hostname: "test-only", last_heartbeat_at: Time.current)
    log = StringIO.new
    logger = ActiveSupport::Logger.new(log)
    ActionMailer::Base.stub(:logger, logger) do
      ActiveJob::Base.stub(:logger, logger) do
        Net::SMTP.stub(:new, ->(*) { raise Net::SMTPAuthenticationError, "CONFIDENTIEL_SIMULE" }) do
          error = assert_raises(OrderSmtpDelivery::Error) { claim(job).perform }
          assert_nil error.cause
        end
      end
    end
    failure = job.reload.failed_execution
    assert failure
    assert_equal "OrderSmtpDelivery::Error", failure.exception_class
    assert_includes failure.message, "authentification refusée"
    refute_includes failure.error.to_json, "CONFIDENTIEL_SIMULE"
    refute_includes log.string, "CONFIDENTIEL_SIMULE"
    assert_equal original, @order.reload.attributes
    assert @order.promotion_reservation.reload.confirmed?
    assert_equal reservation, @order.promotion_reservation.reload.attributes
    assert_no_difference "SolidQueue::Job.count" do
      failure.retry
      OrderMailer.delivery_method = :test
      claim(job).perform
    end
    assert job.reload.finished?
    assert_nil job.failed_execution
    assert_equal original, @order.reload.attributes
  end

  private

  def pay_order(**options)
    @order = quote_and_create(**options)
    checkout.pay!
    webhook
    @order.reload
  end

  def claim(job)
    job.ready_execution.destroy!
    SolidQueue::ClaimedExecution.create!(job: job, process: @queue_process)
  end
end
