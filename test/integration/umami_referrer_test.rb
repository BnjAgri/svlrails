require "test_helper"
require "minitest/mock"

class UmamiReferrerTest < ActionDispatch::IntegrationTest
  test "records the public domain of a referrer without subdomain, path or query" do
    UmamiJob.stub(:website, "fixture") do
      get root_path, headers: { "Referer" => "https://subscriber.press.example.fr/story?token=synthetic" }
      assert_select '[data-referrer="https://example.fr"]', 1

      %w[https://internal.local https://checkout.stripe.com https://spiruline-ventoux-luberon.fr].each do |referrer|
        get root_path, headers: { "Referer" => referrer }
        assert_select "[data-umami-site][data-referrer]", 0
      end
    end
  end
end
