require "application_system_test_case"
require "minitest/mock"
require_relative "../support/annual_report_data"

class AdminAnnualReportsSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers
  include AnnualReportData

  test "annual report is readable on desktop and smartphone with served Bootstrap assets" do
    order = report_order(total: 15825, tax: 825, shipping: 350)
    source = report_source([ movement(order), movement(order, refund: 2550) ])
    sign_in users(:admin)
    Admin::StripeReportTransactions.stub(:new, -> { source }) do
      visit admin_root_path
      click_link "Bilan annuel"
      fill_in "Année", with: "2026"
      click_button "Afficher"
      assert_selector '[data-metric="net"]', text: "132,75 €"
      assert_selector "tbody tr", count: 12
      assert_equal "flex", page.evaluate_script("getComputedStyle(document.querySelector('.row')).display")
      page.execute_script("document.documentElement.style.scrollBehavior = 'auto'")
      [ [ 1440, 1000, "ordinateur" ], [ 390, 844, "smartphone" ] ].each do |width, height, label|
        page.current_window.resize_to(width, height)
        assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
        assert_selector "a", text: "Exporter le CSV"
        FileUtils.mkdir_p(Rails.root.join("tmp/annual-report"))
        page.save_screenshot(Rails.root.join("tmp/annual-report/#{label}.png"))
        page.execute_script("document.querySelector('[data-metric=net]').scrollIntoView({block: 'center'})")
        page.save_screenshot(Rails.root.join("tmp/annual-report/#{label}-totaux.png"))
        page.execute_script("document.querySelector('.table-responsive').scrollIntoView({block: 'start'})")
        assert_equal "auto", page.evaluate_script("getComputedStyle(document.querySelector('.table-responsive')).overflowX")
        page.save_screenshot(Rails.root.join("tmp/annual-report/#{label}-mois.png"))
        page.execute_script("window.scrollTo(0, 0)")
      end
      fill_in "Année", with: "2024"
      click_button "Afficher"
      assert_selector '[data-metric="net"]', text: "0,00 €"
    end
  end
end
