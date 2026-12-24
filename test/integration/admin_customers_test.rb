require "test_helper"
require "csv"

class AdminCustomersTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @customer = users(:customer)
    @customer.update!(first_name: "Camille", last_name: "Rivière")
    @empty = User.new(first_name: "Lou", last_name: "Martin", email: "lou@example.test", password: "example-password")
    @empty.skip_confirmation_notification!
    @empty.save!
  end

  test "directory, details and exports require a confirmed administrator" do
    endpoints = [ admin_customers_path, admin_customer_path(@customer), export_admin_customers_path, admin_customers_path(group: "guests") ]
    endpoints.each do |path|
      get path
      assert_redirected_to new_user_session_path
    end
    sign_in @customer
    endpoints.each do |path|
      get path
      assert_response :forbidden
    end
    sign_out @customer
    admin = users(:admin)
    admin.update_columns(confirmed_at: nil)
    sign_in admin
    get export_admin_customers_path
    assert_response :forbidden
  end

  test "stats include shipped and completed verified sales with port and omit unpaid and sandbox orders" do
    sign_in users(:admin)
    shipped = order(user: @customer, status: :sent, total: 2400)
    order(user: @customer, status: :done, total: 3600, paid_at: 4.days.ago)
    order(user: @customer, status: :pending, total: 7700, paid_at: nil)
    order(user: @customer, status: :paid, total: 6400, paid_at: nil)
    sandbox = order(user: @customer, total: 9900)
    product = Product.create!(name: "Produit fictif", slug: "fictif-clients", price_cents: 500)
    promotion = PromotionCode.create!(code: "TESTCLIENTS", fixed_amount_cents: 100, active: true)
    StripeSandboxRun.create!(order: sandbox, product: product, promotion_code: promotion,
      reference: "SVL-SANDBOX-#{'a' * 32}", account_id: "acct_fixture", key_fingerprint: "0" * 64,
      operator_confirmed_at: Time.current, provenance: "synthetic")

    get admin_root_path
    assert_select "a[href=?]", admin_customers_path, text: "Clients"
    get admin_customers_path
    assert_response :success
    assert_select "tbody tr:first-child", text: /Rivière.*2.*60,00.*30,00/m
    assert_select "tbody tr", text: /Martin.*Non confirmé.*0,00/m
    assert_includes response.headers.fetch("Cache-Control"), "no-store"
    get admin_customer_path(@customer)
    assert_select "a[href=?]", admin_order_path(shipped)
    assert_select "dl dd", text: "2"
    assert_select "dl dd", text: "60,00 €"
    assert_select "dl dd", text: "30,00 €"
    assert_select "a[href=?]", admin_order_path(sandbox), count: 0

    get export_admin_customers_path, params: { customer_search: "Rivière" }
    row = csv_rows.sole
    assert_equal [ "2", "60,00", "30,00" ], row.values_at("commandes_payees", "ca_ttc_eur", "panier_moyen_ttc_eur")
    assert_equal shipped.paid_at.in_time_zone("Europe/Paris").strftime("%Y-%m-%d %H:%M"), row["derniere_commande_payee"]
  end

  test "administrators appear only if they have a verified purchase" do
    admin = users(:admin)
    sign_in admin
    get admin_customers_path
    assert_select "tbody", text: /#{Regexp.escape(admin.email)}/, count: 0
    get admin_customer_path(admin)
    assert_response :not_found
    order(user: admin, status: :pending, paid_at: nil)
    get export_admin_customers_path
    refute_includes csv_rows.map { |row| row.fetch("email") }, admin.email

    order(user: admin, status: :sent, total: 2400)
    get admin_customer_path(admin)
    assert_response :success
    assert_select "dl dd", text: "24,00 €", count: 2
  end

  test "guest purchases group by normalized email and move to the account when attached" do
    sign_in users(:admin)
    newer = order(email: @customer.email.upcase, total: 2300)
    older = order(email: @customer.email, total: 1700, status: :sent, paid_at: 3.days.ago)
    get export_admin_customers_path, params: { group: "guests" }
    assert_equal [ "2", "40,00" ], csv_rows.sole.values_at("commandes_payees", "ca_ttc_eur")
    get admin_customer_path(newer, group: "guests")
    assert_select "a[href=?]", admin_order_path(older)
    assert_select "dl dd", text: "40,00 €"
    assert_select "dl dd", text: "20,00 €"
    older.update!(user: @customer)

    get export_admin_customers_path, params: { group: "guests" }
    assert_equal [ "1", "23,00" ], csv_rows.sole.values_at("commandes_payees", "ca_ttc_eur")
    get export_admin_customers_path, params: { customer_search: @customer.email }
    assert_equal [ "1", "17,00" ], csv_rows.sole.values_at("commandes_payees", "ca_ttc_eur")
    get admin_customer_path(older, group: "guests")
    assert_response :not_found
  end

  test "search, allowlisted sorting, and CSV protection apply to the filtered directory" do
    sign_in users(:admin)
    order(user: @customer, total: 2400)
    @empty.update_columns(last_name: "  =1+1")
    get admin_customers_path, params: { customer_search: "camille rivière" }
    assert_select "tbody tr", count: 1
    assert_select "tbody tr", text: /Rivière/
    get admin_customers_path, params: { customer_search: "%" }
    assert_select "tbody tr", count: 0
    get export_admin_customers_path, params: { sort: "revenue", direction: "desc" }
    assert_equal "Rivière", csv_rows.first["nom"]
    get export_admin_customers_path, params: { sort: "revenue", direction: "asc" }
    assert_equal "Rivière", csv_rows.last["nom"]
    assert_equal "'  =1+1", csv_rows.find { |row| row["email"] == @empty.email }.fetch("nom")
    get admin_customers_path, params: { sort: "unknown", direction: "unknown" }
    assert_response :success
    assert_select 'th[aria-sort="descending"]', text: /Dernière commande payée/
  end

  private

  def order(user: nil, email: user&.email || "invitation@example.test", status: :paid, total: 1750, paid_at: 1.day.ago)
    Order.create!(user: user, customer_email: email, shipping_first_name: "Camille", shipping_last_name: "Exemple",
      shipping_address: "1 rue Fictive", shipping_postcode: "84000", shipping_city: "Ville Exemple",
      status: status, paid_at: paid_at, subtotal_cents: total - 300, shipping_cents: 300, total_cents: total)
  end

  def csv_rows
    assert_response :success
    assert response.body.start_with?("\uFEFF")
    CSV.parse(response.body.delete_prefix("\uFEFF"), headers: true, col_sep: ";").map(&:to_h)
  end
end
