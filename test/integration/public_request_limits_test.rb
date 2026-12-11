require "test_helper"
require "minitest/mock"

class PublicRequestLimitsTest < ActionDispatch::IntegrationTest
  LIMIT_MESSAGE = "Trop de demandes. Veuillez patienter avant de réessayer."

  setup { @namespace = "public-request-limits-#{SecureRandom.hex(8)}" }

  test "direct and modal login share the same limit across cache clients and browsers" do
    credentials = { user: { email: users(:customer).email, password: "wrong-test-password" } }
    Rails.stub(:cache, counter_store) do
      20.times do
        post user_session_path, params: credentials
        assert_response :unprocessable_content
      end
    end

    browser = open_session
    Rails.stub(:cache, counter_store) do
      browser.post user_session_path, params: credentials, headers: { "HTTP_X_SVL_ACCOUNT_MODAL" => "1" }
      assert_equal 429, browser.response.status
      assert_equal LIMIT_MESSAGE, browser.response.body

      travel 5.minutes + 1.second do
        browser.post user_session_path, params: credentials, headers: { "HTTP_X_SVL_ACCOUNT_MODAL" => "1" }
        assert_equal 422, browser.response.status
      end
    end
  end

  test "email requests are generic and rate limited per normalized address on separate IPs" do
    Rails.stub(:cache, counter_store) do
      unconfirmed = User.create!(email: "pending@example.test", password: "password123")
      { user_password_path => users(:customer).email, user_confirmation_path => unconfirmed.email }.each do |path, known_address|
        notices = [ known_address, "missing@example.test" ].map do |address|
          3.times do |index|
            post path, params: { user: { email: index.even? ? address.upcase : address } },
              headers: { "REMOTE_ADDR" => "192.0.2.#{index + 1}" }
            assert_response :redirect
          end
          notice = flash[:notice]
          post path, params: { user: { email: address } }, headers: { "REMOTE_ADDR" => "192.0.2.4" }
          assert_limited
          notice
        end
        assert notices.first.present?
        assert_equal notices.first, notices.last
      end
    end
  end

  test "email requests from one IP are also limited across addresses" do
    Rails.stub(:cache, counter_store) do
      [ user_password_path, user_confirmation_path ].each do |path|
        10.times do |index|
          post path, params: { user: { email: "missing-#{index}@example.test" } }
          assert_response :redirect
        end
        post path, params: { user: { email: "extra@example.test" } }
        assert_limited
      end
    end
  end

  test "contact and both steps of the withdrawal use their configured counters" do
    Rails.stub(:cache, counter_store) do
      5.times do
        post contact_path, params: { contact_request: { name: "Exemple", email: "public@example.test", message: "Message fictif" } }
        assert_response :redirect
      end
      post contact_path, params: { contact_request: { name: "Exemple", email: "public@example.test", message: "Message fictif" } }
      assert_limited

      form = { withdrawal_request: { name: "Exemple", email: "public@example.test", purchase_details: "Commande fictive" } }
      10.times do
        post review_withdrawal_path, params: form
        assert_response :success
      end
      token = css_select("input[name=declaration_token]").sole["value"]
      assert_no_difference "WithdrawalRequest.count" do
        post withdrawal_path, params: { declaration_token: token }
        assert_limited
      end
      post review_withdrawal_path, params: form
      assert_limited
    end
  end

  private

  def counter_store
    ActiveSupport::Cache.lookup_store(:solid_cache_store, namespace: @namespace)
  end

  def assert_limited
    assert_response :too_many_requests
    assert_equal LIMIT_MESSAGE, response.body
    assert_equal "private, no-store", response.headers["Cache-Control"]
  end
end
