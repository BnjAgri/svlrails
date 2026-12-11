require "test_helper"
require "minitest/mock"
require_relative "../support/commercial_checkout_helpers"
require_relative "../support/sendcloud_http_fakes"

class CommercialCheckoutSendcloudTest < ActiveSupport::TestCase
  include CommercialCheckoutHelpers
  include SendcloudHttpFakes
  self.use_transactional_tests = false

  setup do
    setup_commercial_checkout
    configure_http_fakes
    profile = Delivery::CartParcelProfiles::Profile.new(contents: { @product.sku => 2 }, configuration: @configuration,
      reference: "HTTP-FAKE-ONLY", validation_state: "validated")
    @parcels = Delivery::CartParcelProfiles.new(profiles: [ profile ])
  end
  teardown { cleanup_commercial_checkout }

  test "Sendcloud v3 and Stripe doubles complete the integrated checkout without real HTTP" do
    Stripe::StripeClient.stub(:new, ->(*) { flunk "Real Stripe factory forbidden" }) do
      Net::HTTP.stub(:new, ->(*) { flunk "Real HTTP forbidden" }) do
        @order = quote_and_create(promotion: true)
        checkout.pay!
        webhook
        assert @order.reload.paid?
        assert @order.promotion_reservation.reload.confirmed?
      end
    end
    assert_equal "sendcloud-service-points-v3", @order.delivery_snapshot.dig("selection", "service", "source")
    assert_equal "800", @order.delivery_snapshot.dig("parcel", "parcel", "weight", "value")
    assert_equal @configuration.profile_reference, @order.delivery_snapshot.dig("parcel", "configuration_reference")
    assert_equal 2, @requests.count { |http| http.path == "/api/v3/service-points/000042" }
    assert_equal [ "panel.sendcloud.sc" ], @requests.map { |http| http.uri.host }.uniq
    assert_not @requests.any? { |http| http.path.match?(/shipments|labels|parcels|orders/) }
    @requests.select { |http| http.path == "/api/v3/shipping-options" }.each do |http|
      body = JSON.parse(http.body)
      assert_equal false, body["calculate_quotes"]
      assert_equal "800", body.dig("parcels", 0, "weight", "value")
    end
    [ @public_key, @secret_key, @configuration.authorization ].each do |secret|
      assert_not_includes @order.delivery_snapshot.to_json, secret
      assert_not_includes @order.stripe_checkout_attempts.sole.request_payload.to_json, secret
    end
  end

  test "Sendcloud becoming unavailable between quote and confirmation leaves no order or hold" do
    selection = token
    quote = checkout.quote!(request: @request, token: selection, promotion_code: @promotion.code)
    @handlers[[ "POST", "panel.sendcloud.sc", "/api/v3/service-points/000042/check-availability" ]] = ->(*) { SendcloudHttpFakes::Response.new("data" => { "is_available" => false }) }
    assert_no_difference [ "Order.count", "PromotionReservation.count", "SolidQueue::Job.count" ] do
      assert_delivery_error(:service_unavailable) do
        checkout.create!(quote_digest: quote.quote_digest, request: @request, token: selection, promotion_code: @promotion.code)
      end
    end
    assert_empty @sessions.creates
  end
end
