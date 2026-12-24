require "test_helper"
require "minitest/mock"

class SendcloudWebhookTest < ActionDispatch::IntegrationTest
  include ActiveSupport::Testing::TimeHelpers
  include Devise::Test::IntegrationHelpers

  setup do
    freeze_time
    @mail_config = Rails.application.config.x.order_email
    @previous_from = @mail_config.from
    @mail_config.from = "recette@example.test"
    @config = { "SENDCLOUD_WEBHOOK_SIGNATURE_KEY" => "synthetic-webhook-key",
      "SENDCLOUD_SHIPPING_FROM" => 1.day.ago.iso8601 }
    @adapter = OrderMailDeliveryJob.queue_adapter
    OrderMailDeliveryJob.queue_adapter = :solid_queue
    @tracking_url = "https://tracking.eu-central-1-0.sendcloud.sc/forward?code=FICTIF123"
  end

  teardown do
    OrderMailDeliveryJob.queue_adapter = @adapter
    @mail_config.from = @previous_from
  end

  test "a signed scan confirms shipment once and renders the three modes" do
    { "home" => "À domicile", "relay" => "Point Relais", "locker" => "Locker" }.each do |kind, label|
      order = imported_order(kind)
      with_sendcloud(order) do
        assert_difference "SolidQueue::Job.count", 1 do
          submit(event(order))
          assert_response :no_content
          submit(event(order))
          assert_response :no_content
        end
        assert order.reload.sent?
        assert_equal 1.minute.ago, order.sent_at
        arguments = SolidQueue::Job.order(:id).last.arguments.fetch("arguments")
        assert_equal "commercial_order_sent", arguments[1]
        assert_equal [ "Mondial Relay", label, "FICTIF123", @tracking_url ], arguments[3].fetch("args").drop(1)
        mail = OrderMailer.commercial_order_sent(order, "Mondial Relay", label, "FICTIF123", @tracking_url)
        assert_equal "Votre spiruline est en route !", mail.subject
        [ mail.text_part, mail.html_part ].each do |part|
          [ "Bonjour Camille", label, @tracking_url, "FICTIF123", "Benjamin, artisan spirulinier" ].each do |value|
            assert_includes part.body.decoded, value
          end
        end
      end
    end
  end

  test "ignores invalid signatures unknown orders returns old scans and label creation" do
    order = imported_order("home")
    assert_no_difference "SolidQueue::Job.count" do
      submit(event(order), signature: "invalid")
      assert_response :unauthorized
      submit(event(order, parcel: { "order_number" => "9223372036854775807" }))
      submit(event(order, parcel: { "is_return" => true }))
      submit(event(order, parcel: { "status" => { "id" => 1, "message" => "Announced" } }))
      submit(event(order).merge("carrier_status_change_timestamp" => 2.days.ago.to_i * 1000))
      submit({ "action" => "test_webhook" })
      assert_response :no_content
    end
    assert order.reload.paid?
  end

  test "an out of order scan cannot override the latest return status or a completed order" do
    order = imported_order("relay")
    with_sendcloud(order, code: "RETURNED_TO_SENDER") do
      assert_no_difference "SolidQueue::Job.count" do
        submit(event(order))
        assert_response :no_content
      end
      assert order.reload.paid?
    end
    order.update!(status: :done, sent_at: 4.minutes.ago)
    submit(event(order))
    assert_response :no_content
    assert order.reload.done?
    assert_equal 4.minutes.ago, order.sent_at
  end

  test "a missing activation date leaves the webhook disabled" do
    @config.delete("SENDCLOUD_SHIPPING_FROM")
    submit({ "action" => "test_webhook" })
    assert_response :service_unavailable
  end

  test "a different parcel or an untrusted tracking link cannot notify" do
    order = imported_order("home")
    assert_no_difference "SolidQueue::Job.count" do
      with_sendcloud(order) { submit(event(order, parcel: { "id" => 43 })) }
      assert_response :no_content
      @tracking_url = "https://tracking.sendcloud.sc.example.test/forward"
      with_sendcloud(order) { submit(event(order)) }
      assert_response :no_content
    end
    assert order.reload.paid?
  end

  test "retries an eligible scan while Shipments is behind and queues once when it catches up" do
    order = imported_order("home")
    notice = event(order)
    assert_no_difference "SolidQueue::Job.count" do
      with_sendcloud(order, code: nil) { submit(notice) }
      assert_response :service_unavailable
      with_sendcloud(order, code: "ANNOUNCED") { submit(notice) }
      assert_response :service_unavailable
      with_sendcloud(order, tracking_number: nil) { submit(notice) }
      assert_response :service_unavailable
    end
    assert order.reload.paid?
    assert_nil order.sent_at

    with_sendcloud(order) do
      assert_difference "SolidQueue::Job.count", 1 do
        submit(notice)
        assert_response :no_content
        submit(notice)
        assert_response :no_content
      end
    end
    assert order.reload.sent?
  end

  test "an automatically shipped commercial order remains visible to admin and attachable by its customer" do
    customer = users(:customer)
    order = imported_order("locker")
    order.update!(customer_email: customer.email)
    paid_at = order.paid_at
    sign_in users(:admin)
    with_sendcloud(order) do
      submit(event(order))
      assert_response :no_content

      get admin_order_path(order)
      assert_response :success
      assert_select "p", text: "Statut actuel : Expédiée"
      assert_select 'a[href="#sendcloud-title"]', text: "Voir le suivi Sendcloud"
      assert_select "#sendcloud-title", text: "Suivi Sendcloud"
      assert_select "form[action='#{mark_done_admin_order_path(order)}']", count: 0
      assert_select "form[action='#{mark_sent_admin_order_path(order)}']", count: 0
      assert_select "form[action=?] button", refresh_sendcloud_status_admin_order_path(order), text: "Actualiser le suivi"
    end
    sign_out users(:admin)

    sign_in customer
    token = order.signed_id(purpose: :guest_order_claim)
    post claim_order_path, params: { claim_token: token }
    assert_redirected_to order_path(order)
    follow_redirect!
    assert_response :success
    assert_select "p", text: "Statut : Expédiée"
    assert_select "button", text: "Renouveler cette commande"
    get order_history_path
    assert_response :success
    assert_select "tr", text: /N°#{order.id}.*Expédiée.*17,50/m

    assert order.reload.payment_recorded?
    assert_equal paid_at, order.paid_at
    assert_equal 1750, order.total_cents
    assert_equal order.delivery_snapshot, customer.last_paid_delivery
  end

  test "shipment and notification roll back together when queuing fails" do
    order = imported_order("locker")
    with_sendcloud(order) do
      OrderMailer.stub(:commercial_order_sent, ->(*) { raise ActiveJob::EnqueueError }) do
        submit(event(order))
        assert_response :service_unavailable
      end
    end
    assert order.reload.paid?
    assert_nil order.sent_at
  end

  private

  def imported_order(kind)
    Order.create!(customer_email: "camille@example.test", shipping_first_name: "Camille", shipping_last_name: "Exemple",
      shipping_address: "1 rue Fictive", shipping_postcode: "84000", shipping_city: "Ville Exemple",
      status: :paid, paid_at: 2.minutes.ago, subtotal_cents: 1750, total_cents: 1750,
      commercial_version: "test", currency: "EUR", pricing_policy_version: "test",
      quote_digest: "0" * 64, fiscal_snapshot: { "version" => "test" },
      delivery_snapshot: { "policy_version" => "test", "net_cents" => 0, "selection" => { "service" => { "kind" => kind } } },
      tax_breakdown: [ { "net_cents" => 1750, "total_excl_tax_cents" => 1659, "tax_cents" => 91 } ],
      sendcloud_integration_id: 12, sendcloud_order_id: SecureRandom.random_number(1..1_000_000))
  end

  def event(order, parcel: {})
    { "action" => "parcel_status_changed", "carrier_status_change_timestamp" => 1.minute.ago.to_i * 1000,
      "parcel" => { "id" => 42, "order_number" => order.id.to_s, "is_return" => false, "tracking_number" => "FICTIF123",
        "carrier" => { "name" => "Mondial Relay" }, "status" => { "id" => 3, "message" => "En route to sorting center" } }.merge(parcel) }
  end

  def submit(event, signature: nil)
    body = JSON.pretty_generate(event)
    signature ||= OpenSSL::HMAC.hexdigest("SHA256", @config.fetch("SENDCLOUD_WEBHOOK_SIGNATURE_KEY"), body)
    original = ENV.method(:[])
    ENV.stub(:[], ->(key) { @config.fetch(key) { original.call(key) } }) do
      post sendcloud_webhook_path, params: body, headers: { "CONTENT_TYPE" => "application/json", "Sendcloud-Signature" => signature }
    end
  end

  def with_sendcloud(order, code: "TO_SORTING", tracking_number: "FICTIF123")
    http = Object.new
    tracking_url = @tracking_url
    http.define_singleton_method(:get) do |path, _params = {}|
      case path
      when "orders/#{order.sendcloud_order_id}"
        { "data" => { "id" => order.sendcloud_order_id, "order_id" => "svlrails:#{order.id}",
          "order_number" => order.id.to_s, "order_details" => { "integration" => { "id" => 12 } } } }
      when "shipments"
        next { "data" => [] } if code.nil?

        { "data" => [ { "order_number" => order.id.to_s, "errors" => [], "parcels" => [
          { "id" => 42, "status" => { "code" => code }, "tracking_number" => tracking_number, "tracking_url" => tracking_url }
        ] } ] }
      else
        raise "Unexpected Sendcloud request"
      end
    end
    Delivery::SendcloudOrders.stub(:build, Delivery::SendcloudOrders.new(http: http)) { yield }
  end
end
