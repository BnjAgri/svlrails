require "application_system_test_case"

class OrderRenewalsSystemTest < ApplicationSystemTestCase
  setup do
    customer = users(:customer)
    @order = orders(:guest)
    @order.update!(user: customer, status: :done, paid_at: Time.current, subtotal_cents: 7500, total_cents: 7500)
    @pot = Product.create!(name: "Pot de spiruline", slug: "pot-renouvellement", price_cents: 3500)
    @sachet = Product.create!(name: "Sachet indisponible", slug: "sachet-indisponible", price_cents: 1500,
      temporarily_unavailable: true)
    @order.order_items.create!(product: @pot, quantity: 2, unit_price_cents: 3000)
    @order.order_items.create!(product: @sachet, quantity: 1, unit_price_cents: 1500)

    visit new_user_session_path(account_destination: "orders")
    within "main" do
      fill_in "Adresse e-mail", with: customer.email
      fill_in "Mot de passe", with: "password123"
      click_button "Se connecter"
    end
    assert_current_path order_history_path
  end

  test "renewal from history fills an empty cart and explains the price and availability changes" do
    renew_from_history

    assert_text "Ajout au panier — Pot de spiruline × 2 (prix actuel 35,00 €)."
    assert_text "Quantités non reprises — Sachet indisponible × 1 (indisponible)."
    assert_field "quantity-#{@pot.id}", with: "2"
    assert_selector "#cart-subtotal", exact_text: "70,00 €"
  end

  test "renewal adds to a matching cart line and the customer can edit the quantity" do
    add_pot_to_cart
    renew_from_history

    assert_field "quantity-#{@pot.id}", with: "4"
    assert_selector "#cart-subtotal", exact_text: "140,00 €"
    assert_no_selector "#cart-product-#{@sachet.id}"
    within "#cart-product-#{@pot.id}" do
      find_button("Modifier").execute_script(<<~JS)
        this.form.elements.quantity.value = "3"
        this.form.requestSubmit(this)
      JS
    end
    assert_selector "#cart-subtotal", exact_text: "105,00 €"
    assert_field "quantity-#{@pot.id}", with: "3"
  end

  test "renewal explains a fully unavailable order and preserves the cart" do
    add_pot_to_cart
    @pot.update!(temporarily_unavailable: true)
    renew_from_history

    assert_text "Aucun article ajouté."
    assert_text "Pot de spiruline × 2 (indisponible)"
    assert_selector "#cart-product-#{@pot.id}", text: "Quantité : 2"
  end

  private

  def add_pot_to_cart
    visit shop_product_path(slug: @pot.slug)
    find_button("Ajouter au panier").execute_script(<<~JS)
      this.form.elements.quantity.value = "2"
      this.form.requestSubmit(this)
    JS
    assert_current_path cart_path
    assert_field "quantity-#{@pot.id}", with: "2"
    visit order_history_path
  end

  def renew_from_history
    find_link("N°#{@order.id}", href: order_path(@order)).execute_script("this.click()")
    assert_current_path order_path(@order)
    find_button("Renouveler cette commande").execute_script("this.click()")
    assert_current_path cart_path
  end
end
