require "test_helper"
require "minitest/mock"
require_relative "../support/sendcloud_label_helpers"
require_relative "../support/sendcloud_label_ui"

class AdminSendcloudLabelsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include SendcloudLabelHelpers
  self.use_transactional_tests = false
  teardown { cleanup_label }
  setup do
    setup_label
    sign_in users(:admin)
  end

  test "ordinary admin UI and routes remain closed even in Rails test" do
    no_label_network do
      get admin_order_path(@order)
      assert_select "input[name=confirm_label]", count: 0
      assert_select "button", text: "Créer l’étiquette simulée", count: 0
      post create_label_admin_order_path(@order), params: { confirm_label: "1", weight_grams: "650" }
      assert_response :forbidden
      get label_admin_order_path(@order, paper_size: "A4")
      assert_response :forbidden
    end
    assert_nil @order.reload.sendcloud_shipment
  end

  test "injected test workflow accepts final corrected weight and re-downloads PDF without purchase" do
    SendcloudLabelUi.with_service(@label_service) do
      no_label_network do
        post create_label_admin_order_path(@order), params: { confirm_label: "1", weight_grams: "650", contract_id: "999", sender_id: 999, status: "paid" }
        assert_redirected_to admin_order_path(@order)
        follow_redirect!
        assert_select "a[href=?]", label_admin_order_path(@order, paper_size: "A4")
        assert_select "a[href=?]", label_admin_order_path(@order, paper_size: "A6")
        assert_select "button", text: "Créer l’étiquette simulée", count: 0
        assert_no_match "untrusted.example", response.body
        2.times do
          get label_admin_order_path(@order, paper_size: "A4")
          assert_response :success
          assert_equal "application/pdf", response.media_type
          assert_equal @label_client.pdf, response.body
          assert_match(/attachment/, response.headers["Content-Disposition"])
          assert_equal "no-store", response.headers["Cache-Control"]
          assert_equal "no-referrer", response.headers["Referrer-Policy"]
        end
      end
    end
    assert_equal "650", @label_client.purchases.sole.dig("parcels", 0, "weight", "value")
  end

  test "confirmation missing and unpaid order render useful refusal" do
    SendcloudLabelUi.with_service(@label_service) do
      post create_label_admin_order_path(@order), params: { weight_grams: "650" }
      assert_response :unprocessable_entity
      assert_select ".alert-danger", text: /Confirmez explicitement/
      @order.update!(status: :pending)
      post create_label_admin_order_path(@order), params: { confirm_label: "1" }
      assert_response :unprocessable_entity
      assert_select ".alert-danger", text: /doit être payée/
    end
    assert_empty @label_client.purchases
  end

  test "timeout offers GET reconciliation and preserves one purchase" do
    SendcloudLabelUi.with_service(@label_service) do
      @label_client.error = Timeout::Error.new
      post create_label_admin_order_path(@order), params: { confirm_label: "1", weight_grams: "650" }
      assert_response :unprocessable_entity
      assert_select "button", text: "Rechercher l’expédition existante"
      @label_client.error = nil
      post create_label_admin_order_path(@order), params: { confirm_label: "1" }
      assert_redirected_to admin_order_path(@order)
      assert_equal 1, @label_client.purchases.size
    end
  end

  test "visitor customer revoked administrator and CSRF cannot create or download" do
    SendcloudLabelUi.with_service(@label_service) do
      sign_out users(:admin)
      post create_label_admin_order_path(@order), params: { confirm_label: "1" }
      assert_redirected_to new_user_session_path
      get label_admin_order_path(@order, paper_size: "A4")
      assert_redirected_to new_user_session_path
      sign_in users(:customer)
      post create_label_admin_order_path(@order), params: { confirm_label: "1" }
      assert_response :forbidden
      get label_admin_order_path(@order, paper_size: "A4")
      assert_response :forbidden
      sign_out users(:customer)
      sign_in users(:admin)
      previous = ActionController::Base.allow_forgery_protection
      begin
        ActionController::Base.allow_forgery_protection = true
        post create_label_admin_order_path(@order), params: { confirm_label: "1" }
        assert_response :unprocessable_entity
      ensure
        ActionController::Base.allow_forgery_protection = previous
      end
      users(:admin).update!(admin: false)
      get label_admin_order_path(@order, paper_size: "A4")
      assert_response :forbidden
    end
    assert_empty @label_client.purchases
    assert_empty @label_client.documents
  end

  test "development production deny HTTP actions despite injected capability params cookies and admin" do
    SendcloudLabelUi.with_service(@label_service) do
      %w[development production].each do |environment|
        Rails.stub(:env, ActiveSupport::StringInquirer.new(environment)) do
          cookies[:sendcloud_enabled] = "true"
          post create_label_admin_order_path(@order), params: { confirm_label: "1", enabled: "true", test: "true", weight_grams: "650" }
          assert_response :forbidden
          get label_admin_order_path(@order, paper_size: "A4")
          assert_response :forbidden
        end
      end
    end
    assert_empty @label_client.purchases
    assert_empty @label_client.reads
  end
end
