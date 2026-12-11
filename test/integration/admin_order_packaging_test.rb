require "test_helper"
require "minitest/mock"

class AdminOrderPackagingTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @order = orders(:guest)
    weights = YAML.safe_load_file(Rails.root.join("config/product_shipping_weights.yml"), aliases: false)
    @products = YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml"), aliases: false).to_h do |entry|
      product = Product.create!(entry.merge(weights.fetch(entry.fetch("sku"))))
      [ product.sku, product ]
    end
    sign_in users(:admin)
  end

  test "Duo displays E5 measured dimensions and distinguishes estimate from reference weighing" do
    add_item("SVL-PAIL-P250", 2)
    show_preparation
    within_preparation do
      assert_select "dd", text: "Enveloppe à bulles E/5"
      assert_select "dd", text: "240 × 280 × 50 mm"
      assert_select "dd", text: "610 g (produits conditionnés + tare)"
      assert_select "dd", text: "620 g (référence constatée ou estimation supérieure)"
      assert_select "dd", text: "620 g — Deux pots de 250 g (composition identique)"
      assert_select ".alert-warning", text: /Capacité à vérifier/, count: 0
      assert_select "p", text: /n’est pas une pesée de cette commande/
      assert_select "p", text: /Poids proposé par défaut, modifiable directement en grammes/
      assert_select "p", text: /Peser le colis fermé/, count: 0
      assert_select "form[action=?]", prepare_parcel_admin_order_path(@order), count: 1
      assert_select "input[name=weight_grams][value='620']"
    end
  end

  test "G7 flexible family displays estimated composition and the distinct reference trial" do
    add_item("SVL-PAIL-S100", 2)
    add_item("SVL-COMP-100", 2)
    add_item("SVL-SPIRATHLON-110", 2)
    show_preparation
    within_preparation do
      assert_select "dd", text: "Enveloppe à bulles G/7"
      assert_select "dd", text: "350 × 260 × 100 mm"
      assert_select "dd", text: "700 g (produits conditionnés + tare)"
      assert_select "dd", text: "700 g — Six sachets souples, références non précisées"
      assert_select ".alert-warning", text: /Capacité à vérifier/, count: 0
    end
  end

  test "three pots display measured carton M with the unaltered observed gross weight" do
    add_item("SVL-PAIL-P250", 3)
    show_preparation
    within_preparation do
      assert_select "dd", text: "Carton M"
      assert_select "dd", text: "280 × 130 × 150 mm"
      assert_select "dd", text: "1045 g (produits conditionnés + tare)"
      assert_select "dd", text: "1350 g (référence constatée ou estimation supérieure)"
      assert_select "dd", text: "1350 g — Trois pots de 250 g (composition identique)"
      assert_select ".alert-warning", text: /Capacité à vérifier/, count: 0
    end
  end

  test "mixed composition advises carton with explicit manual verification" do
    add_item("SVL-PAIL-P250", 1)
    add_item("SVL-PAIL-S100", 1)
    show_preparation
    within_preparation do
      assert_select "dd", text: "Carton M"
      assert_select "dd", text: "555 g (produits conditionnés + tare)"
      assert_select "dd", text: "600 g (estimation prudente)"
      assert_select ".alert-warning", text: /Capacité à vérifier.*poids peut être préparé sans validation individuelle/
      assert_select "dd", text: /composition identique/, count: 0
    end
  end

  test "unvalidated small soft and oversized carton baskets retain a manual warning" do
    [ [ "SVL-PAIL-S100", 3, "Enveloppe à bulles E/5" ],
      [ "SVL-PAIL-S100", 7, "Carton M" ], [ "SVL-PAIL-P250", 4, "Carton M" ] ].each do |sku, quantity, name|
      @order.order_items.destroy_all
      add_item(sku, quantity)
      show_preparation
      within_preparation do
        assert_select "dd", text: name
        assert_select ".alert-warning", text: /Capacité à vérifier/
      end
    end
  end

  test "missing weight or historical SKU disagreement never borrows a reference weighing" do
    item = add_item("SVL-PAIL-P250", 2)
    item.product.update!(shipping_weight_grams: nil)
    show_preparation
    within_preparation do
      assert_select ".alert-warning", text: /poids produit absent/
      assert_select "dd", text: /Indisponible : poids des produits/
      assert_select "dd", text: /composition identique/, count: 0
    end
    item.product.update!(shipping_weight_grams: 300, sku: "REPLACED-REFERENCE")
    OrderItem.where(id: item.id).update_all(product_sku: "SVL-PAIL-P250", discount_cents: 0, tax_rate_bps: 0,
      total_excl_tax_cents: item.unit_price_cents * 2, tax_cents: 0)
    show_preparation
    within_preparation { assert_select ".alert-warning", text: /référence historique différente/ }
  end

  test "empty and unknown orders require manual composition verification" do
    show_preparation
    within_preparation { assert_select ".alert-warning", text: /composition de commande absente ou produit non reconnu/ }
    product = Product.create!(name: "Unknown", slug: "unknown-packaging", price_cents: 100, shipping_weight_grams: 110)
    @order.order_items.create!(product: product, quantity: 1, unit_price_cents: 100)
    show_preparation
    within_preparation { assert_select ".alert-warning", text: /produit non reconnu/ }
  end

  test "browser inputs cannot replace server order contents weights or shipping state" do
    add_item("SVL-PAIL-P250", 2)
    order_before = @order.attributes
    items_before = @order.order_items.map(&:attributes)
    products_before = @products.values.map(&:attributes)
    assert_no_difference [ "Order.count", "OrderItem.count", "StripeCheckoutAttempt.count", "SolidQueue::Job.count" ] do
      show_preparation(params: { packaging_id: "CARTON_M", quantity: 1000, shipping_weight_grams: 9999,
        weight_grams: 9999, lines: [ { sku: "SVL-SPIRATHLON-110", quantity: 99 } ], status: "sent", observed_reference_weight_grams: 700 })
    end
    within_preparation do
      assert_select "dd", text: "Enveloppe à bulles E/5"
      assert_select "dd", text: "610 g (produits conditionnés + tare)"
      assert_select "dd", text: "620 g (référence constatée ou estimation supérieure)"
    end
    assert_equal order_before, @order.reload.attributes
    assert_equal items_before, @order.order_items.reload.map(&:attributes)
    assert_equal products_before, @products.values.map { |product| product.reload.attributes }
    assert_raises(CommercialCheckoutAccess::Closed) { CommercialCheckoutAccess.public! }
  end

  test "packaging details stay behind the admin authorization" do
    add_item("SVL-PAIL-P250", 2)
    sign_out users(:admin)
    get admin_order_path(@order)
    assert_redirected_to new_user_session_path
    assert_select "#parcel-preparation-title", count: 0
    sign_in users(:customer)
    get admin_order_path(@order)
    assert_response :forbidden
    assert_select "#parcel-preparation-title", count: 0
  end

  private

  def add_item(sku, quantity)
    @order.order_items.create!(product: @products.fetch(sku), quantity: quantity, unit_price_cents: 100)
  end

  def show_preparation(**options)
    Delivery::HttpJson.stub(:new, ->(*) { flunk "Delivery HTTP forbidden" }) do
      Stripe::StripeClient.stub(:new, ->(*) { flunk "Stripe client forbidden" }) do
        get admin_order_path(@order), **options
      end
    end
    assert_response :success
  end

  def within_preparation(&block)
    assert_select "section[aria-labelledby=parcel-preparation-title]", &block
  end
end
