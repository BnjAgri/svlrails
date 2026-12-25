require "test_helper"
require "minitest/mock"
require_relative "../support/annual_report_data"

class AdminAnnualReportsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include AnnualReportData

  test "HTML and CSV require a confirmed administrator" do
    [ admin_annual_report_path, admin_annual_report_path(format: :csv) ].each do |path|
      get path
      if path.end_with?(".csv")
        assert_response :unauthorized
      else
        assert_redirected_to new_user_session_path
      end
      sign_in users(:customer)
      get path
      assert_response :forbidden
      sign_out users(:customer)
    end
    admin = users(:admin)
    admin.update_columns(confirmed_at: nil)
    sign_in admin
    get admin_annual_report_path
    assert_response :forbidden
  end

  test "dashboard report monthly figures and Excel export agree" do
    sign_in users(:admin)
    order = report_order
    source = report_source([ movement(order), movement(order, refund: 255) ])
    Admin::StripeReportTransactions.stub(:new, -> { source }) do
      get admin_root_path
      assert_select "a[href=?]", admin_annual_report_path, text: "Bilan annuel"
      get admin_annual_report_path, params: { year: 2026 }
      assert_response :success
      assert_select '[data-metric="net"]', text: "8,00 €"
      assert_select "tbody tr", count: 12
      assert_select "tbody tr:last-child td" do |cells|
        assert_equal [ "1", "10,00 €", "10,55 €", "0,55 €", "0,00 €", "2,55 €", "8,00 €" ], cells.map(&:text)
      end
      assert_includes response.body, "12 décembre 2026"
      assert_includes response.headers["Cache-Control"], "no-store"
      get admin_annual_report_path(format: :csv), params: { year: 2026 }
      assert_response :success
      assert response.body.start_with?("\uFEFF")
      assert_includes response.body, "\r\n"
      rows = CSV.parse(response.body.delete_prefix("\uFEFF"), headers: true, col_sep: ";")
      assert_equal [ "10,55", "-2,55" ].sort, rows.map { |row| row["montant_ttc_eur"] }.sort
      assert_includes response.headers["Content-Disposition"], "partiel"
    end
  end

  test "default year uses Paris and failures disable export" do
    sign_in users(:admin)
    source = ->(_) { raise Admin::StripeReportTransactions::Unavailable }
    Admin::StripeReportTransactions.stub(:new, -> { source }) do
      travel_to Time.utc(2026, 12, 31, 23, 30) do
        get admin_annual_report_path
        assert_select 'input[name="year"][value="2027"]'
        assert_select "a", text: "Exporter le CSV", count: 0
        assert_select '[data-metric="net"]', text: "Indisponible"
      end
      get admin_annual_report_path(format: :csv)
      assert_response :service_unavailable
      get admin_annual_report_path, params: { year: 10000 }
      assert_response :bad_request
    end
  end
end
