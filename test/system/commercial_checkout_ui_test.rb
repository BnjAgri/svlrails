require "application_system_test_case"
require_relative "../support/umami_browser"
require_relative "../support/sendcloud_picker_browser"
require_relative "../support/commercial_checkout_ui"

class CommercialCheckoutUiSystemTest < ApplicationSystemTestCase
  include SendcloudPickerBrowser
  include UmamiBrowser
  self.use_transactional_tests = false

  setup do
    @initial_attempts = CheckoutAttempt.pluck(:id)
    @product = Product.create!(name: "Pot fictif 250 g", slug: "pot-system-ui", sku: "TEST-SYSTEM-UI", price_cents: 3000,
      packaging_type: "Pot", net_weight_grams: 250, active: true)
    @fixture = CommercialCheckoutUi::Fixture.new(@product)
  end

  teardown do
    CommercialCheckoutUi.fixture = nil
    CheckoutAttempt.where.not(id: @initial_attempts).delete_all
    PromotionCode.where(code: "SYSTEMUI").destroy_all
    @product.destroy!
    page.current_window.resize_to(1400, 1000)
  end

  test "browser validation speaks French and accepts corrected checkout fields" do
    add_cart
    CommercialCheckoutUi.render_with(@fixture) do
      visit commercial_checkout_url
      click_button "Choisir mon Point Relais ou Locker"
      assert_equal "Ce champ est obligatoire.", page.evaluate_script("document.querySelector('#guest_email').validationMessage")
      fill_in "E-mail", with: "invite"
      click_button "Choisir mon Point Relais ou Locker"
      assert_equal "Saisissez une adresse e-mail valide.", page.evaluate_script("document.querySelector('#guest_email').validationMessage")

      fill_guest
      fill_in "Code postal", with: "123"
      click_button "Choisir mon Point Relais ou Locker"
      assert_equal "Saisissez un code postal à cinq chiffres.", page.evaluate_script("document.querySelector('#guest_postcode').validationMessage")
      fill_in "Code postal", with: "84000"
      assert_equal "", page.evaluate_script("document.querySelector('#guest_postcode').validationMessage")
    end
  end

  test "modal login restores a Locker and draft across reloads before explicit verification" do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    user = users(:customer)
    @fixture.relay.kind = "locker"
    @fixture.relay.overrides["name"] = "Locker fictif de reprise"
    page.current_window.resize_to(390, 844)
    add_cart

    CommercialCheckoutUi.render_with(@fixture) do
      visit commercial_checkout_url
      fill_guest
      choose_pickup_point
      assert_selector "#checkout-summary", text: "Locker fictif de reprise"
      fill_in "guest_email", with: ""
      click_button "Déjà client ? Retrouver mes coordonnées"
      within("#customer-account.show form[data-client-auth-form]") do
        fill_in "Adresse e-mail", with: user.email
        fill_in "Mot de passe", with: "password123"
        click_button "Se connecter"
      end

      assert_selector "#checkout-resumed-pickup", text: "Locker fictif de reprise"
      assert_field "guest_email", with: user.email
      assert_field "guest_first_name", with: "Alice"
      assert_field "guest_street", with: "1 rue Fictive"
      assert_selector ".svl-cart-badge", text: "2"
      assert_no_selector "#checkout-total"

      calls = @fixture.relay.verifications.size
      page.refresh
      assert_selector "#checkout-resumed-pickup", text: "Locker fictif de reprise"
      assert_field "guest_first_name", with: "Alice"
      assert_equal calls, @fixture.relay.verifications.size
      # Exercise the submitter without depending on WebDriver's pointer or focus after a reload.
      find_button("Vérifier le point conservé").execute_script("this.click()")
      assert_selector "#checkout-summary", text: "Locker fictif de reprise"
      assert_selector "#checkout-total", text: "60,00 €"
      assert_operator @fixture.relay.verifications.size, :>, calls
    end
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  test "Home and Corsica use the real multi-action form with CSRF enabled" do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    @fixture.home.overrides["phone_required"] = true
    add_cart
    CommercialCheckoutUi.render_with(@fixture) do
      visit commercial_checkout_url
      fill_in "E-mail", with: "client@example.test"
      fill_in "Prénom", with: "Alice"
      fill_in "guest_last_name", with: "Exemple"
      fill_in "Adresse de livraison ou de recherche des relais", with: "1 rue Fictive"
      fill_in "Code postal", with: "20000"
      fill_in "Commune", with: "Ville de test"
      choose "guest_mode_home"
      assert_text "numéro de téléphone"
      fill_in "guest_phone", with: "0600000000"
      assert_selector "#checkout-summary", text: "Livraison à domicile"
      assert_selector "#checkout-summary", text: "Adresse de livraison à domicile"
      assert_selector "#checkout-total", text: "65,90 €"
      assert_selector "#checkout-summary", text: "0600000000"
      assert_equal 0, Order.where.not(commercial_version: nil).count
    end
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  test "home retries technical failures and recalculates after changing the address" do
    @fixture.home.failure = Timeout::Error.new
    add_cart
    CommercialCheckoutUi.render_with(@fixture) do
      visit commercial_checkout_url
      fill_guest
      choose "guest_mode_home"
      assert_selector "#checkout-errors", text: "La vérification de la livraison à domicile a échoué. Réessayez."
      @fixture.home.failure = nil
      click_button "Réessayer la vérification"
      assert_selector "#checkout-total", text: "65,90 €"
      assert_current_path commercial_checkout_path
      assert_no_button "Réessayer la vérification"

      @fixture.home.overrides["available"] = false
      fill_in "guest_street", with: "2 rue Fictive"
      assert_selector "#checkout-errors", text: "La livraison à domicile n’est pas disponible pour cette commande."
      assert_no_button "Réessayer la vérification"
      assert_field "guest_email", with: "invite@example.test"
      @fixture.home.overrides.delete("available")
      fill_in "guest_street", with: "3 rue Fictive"
      assert_selector "#checkout-summary", text: "3 rue Fictive"
      assert_selector "#checkout-total", text: "65,90 €"
      assert_current_path commercial_checkout_path
    end
  end

  test "checkout records the mode and only confirmed pickup selections" do
    @fixture = CommercialCheckoutUi::Fixture.new(@product, relay: DeliveryFakes::NearbyPoints.new)
    add_cart
    CommercialCheckoutUi.render_with(@fixture) do
      simulate_umami do
        visit commercial_checkout_url
        click_button "Choisir mon Point Relais ou Locker"
        assert_no_selector "#checkout-total"
        assert_equal [ "/commande", "begin_checkout" ],
          page.evaluate_script("metrics.map(m => m.name || m.url)")
        fill_guest
        choose_pickup_point(reference: "001234")
        assert_selector "#checkout-errors"
        assert_equal [ "/commande", "begin_checkout", "select_shipping" ],
          page.evaluate_script("metrics.map(m => m.name || m.url)")
        choose_pickup_point(reference: "000043")
        assert_selector "#checkout-summary", text: "Locker fictif de test"
        choose_pickup_point(button: "Changer le point de retrait")
        assert_selector "#checkout-summary", text: "Relais fictif de test"
        assert_equal [ "/commande", "begin_checkout", "select_shipping", "select_pickup_point", "select_pickup_point" ],
          page.evaluate_script("metrics.map(m => m.name || m.url)")
        assert_equal [ "pickup", "locker", "relay" ], page.evaluate_script("metrics.flatMap(m => m.data?.mode || [])")
        assert_equal [ { "mode" => "pickup" }, { "mode" => "locker" }, { "mode" => "relay" } ],
          page.evaluate_script("metrics.flatMap(m => m.data || [])")
      end
    end
  end

  test "picker options and pickup quotes work at mobile and desktop widths" do
    @fixture = CommercialCheckoutUi::Fixture.new(@product, relay: DeliveryFakes::NearbyPoints.new)
    PromotionCode.create!(code: "SYSTEMUI", fixed_amount_cents: 1, active: true)
    add_cart

    CommercialCheckoutUi.render_with(@fixture) do
      [ [ 400, 824 ], [ 1440, 1000 ] ].each do |width, height|
        page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
          width: width, height: height, deviceScaleFactor: 1, mobile: false)
        visit commercial_checkout_url
        fill_guest
        fill_in "Code promotionnel", with: "SYSTEMUI"
        choose_pickup_point(reference: "000043")
        assert_equal({ "apiKey" => "test-public-key", "country" => "fr", "language" => "fr-fr", "postalCode" => "84000",
          "city" => "Ville de test", "carriers" => "mondial_relay" }, page.evaluate_script("window.testPicker.options"))
        assert_current_path commercial_checkout_path
        assert_selector "#checkout-summary-heading:focus"
        assert_selector "#checkout-summary", text: /Locker fictif de test.*20 avenue Fictive/m
        assert_equal "000043", quoted_pickup_reference
        assert_selector ".svl-checkout-shipping", text: "3,50 €"
        assert_button "Commander et payer 63,49 €"
        assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")

        choose_pickup_point(button: "Changer le point de retrait")
        assert_field "guest_email", with: "invite@example.test"
        assert_selector "#checkout-summary", text: /Relais fictif de test.*2 place Fictive/m
        assert_equal "000042", quoted_pickup_reference
        assert_selector "#checkout-total", text: "63,49 €"
      end
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  test "closing or failing the picker preserves the form and allows another mode" do
    add_cart
    CommercialCheckoutUi.render_with(@fixture) do
      visit commercial_checkout_url
      fill_guest
      open_pickup_picker
      page.execute_script("window.testPicker.failure(['Closed'])")
      assert_selector 'button[data-guest-checkout-target="search"]:focus'
      assert_field "guest_street", with: "1 rue Fictive"
      assert_no_selector "#checkout-total"
      open_pickup_picker
      page.execute_script("window.testPicker.failure(['Indisponible'])")
      assert_text "Le sélecteur de points de retrait ne répond pas. Réessayez."
      assert_no_selector "#checkout-total"
      choose "guest_mode_home"
      assert_selector "#checkout-total", text: "65,90 €"
      assert_field "guest_email", with: "invite@example.test"
    end
  end

  test "responsive guest quote supports keyboard selection promotions and confirmation without payment" do
    PromotionCode.create!(code: "SYSTEMUI", fixed_amount_cents: 1, active: true)
    initial_orders = Order.count
    initial_reservations = PromotionReservation.count
    add_cart
    assert_button "Commander", disabled: true
    CommercialCheckoutUi.render_with(@fixture) do
      [ 320, 390, 768, 1440 ].each do |width|
        page.current_window.resize_to(width, 1100)
        visit commercial_checkout_url
        assert_selector "h1", count: 1
        assert_selector "input[name='guest[mode]'][value=home]:not([disabled])"
        overflow = page.evaluate_script("Array.from(document.querySelectorAll('main *')).filter(el => el.getBoundingClientRect().right > window.innerWidth).map(el => [el.tagName, el.className, el.getBoundingClientRect().right])")
        assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Checkout overflow at #{width}px: #{overflow.inspect}"
        page.save_screenshot("/tmp/svl21ob3-checkout-#{width}.png") if [ 390, 1440 ].include?(width)
      end
      fill_guest
      choose_pickup_point(keyboard: true)
      assert_selector "#checkout-total", text: "60,00 €"
      fill_in "Code promotionnel", with: "SYSTEMUI"
      assert_text "Vos informations ont changé"
      assert_no_button "checkout-pay"
      click_button "Appliquer"
      assert_selector "#checkout-total", text: "63,49 €"
      assert_button "checkout-pay"
      page.current_window.resize_to(390, 1100)
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Summary overflow"
      page.execute_script("document.getElementById('checkout-summary').scrollIntoView({behavior: 'instant', block: 'start'})")
      page.save_screenshot("/tmp/svl21ob3-summary-390.png")
      fill_in "Adresse de livraison ou de recherche des relais", with: "3 rue Fictive"
      assert_text "Vérifiez à nouveau votre livraison"
      assert_no_selector "#checkout-total"
      assert_button "Actualiser le récapitulatif", disabled: true
      assert_no_button "checkout-pay"
      choose_pickup_point
      assert_selector "#checkout-total", text: "63,49 €"
    end
    assert_equal initial_orders, Order.count
    assert_equal initial_reservations, PromotionReservation.count
  end

  test "cart retains unavailable references and provides an accessible removal at mobile width" do
    add_cart
    @product.update!(temporarily_unavailable: true)
    page.current_window.resize_to(320, 900)
    visit cart_url
    assert_text "Produit indisponible"
    assert_text "Pot fictif 250 g"
    assert_no_text "Pot — 250 g"
    assert_no_selector "input[name=quantity]"
    assert_button "Commander", disabled: true
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "Cart overflow"
    page.save_screenshot("/tmp/svl21ob3-cart-unavailable-320.png")
    find("button[aria-label='Supprimer Pot fictif 250 g']").send_keys(:enter)
    assert_text "Votre panier est vide"
  end

  test "ten sachet offer stays usable on mobile and carries its price through the quote" do
    @product.update!(name: "Paillettes 100 g", sku: "SVL-PAIL-S100", price_cents: 1750,
      net_weight_grams: 100, shipping_weight_grams: 110, packaging_type: "Sachet souple")
    @fixture = CommercialCheckoutUi::Fixture.new(@product, quantity: 10)
    PromotionCode.create!(code: "SYSTEMUI", discount_percent: "10", active: true)
    page.current_window.resize_to(390, 1000)
    visit shop_url
    within "#lot-dix-sachets" do
      assert_text "150 € TTC"
      assert_text "Économisez 25 € par rapport à l’achat à l’unité"
      assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth"), "Lot offer overflows on mobile"
      page.save_screenshot("/tmp/svl-b10b-lot-390.png")
      click_button "Ajouter les 10 sachets au panier"
    end
    assert_selector "#cart-subtotal", text: "150,00 €"
    assert_button "Commander", disabled: true
    CommercialCheckoutUi.render_with(@fixture) do
      visit commercial_checkout_url
      fill_guest
      choose_pickup_point
      assert_selector "#checkout-total", text: "150,00 €"
      assert_selector "#checkout-summary", text: "Remise par lot"
      fill_in "Code promotionnel", with: "SYSTEMUI"
      click_button "Appliquer"
      assert_selector "#checkout-total", text: "135,00 €"
      assert_selector ".svl-checkout-discount", text: "15,00 €"
      assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth"), "Lot quote overflows on mobile"
      page.save_screenshot("/tmp/svl-b10b-quote-390.png")
    end
  end

  test "without JavaScript server revalidates changed addresses and keeps entered fields" do
    add_cart
    initial_orders = Order.count
    CommercialCheckoutUi.render_with(@fixture) do
      visit commercial_checkout_url
      fill_guest
      choose_pickup_point
      assert_selector "#checkout-total"
      page.execute_script("document.querySelector('[data-controller=guest-checkout]').removeAttribute('data-controller')")
      fill_in "Adresse de livraison ou de recherche des relais", with: "3 rue Fictive"
      check "terms_accepted"
      click_button "checkout-pay"
      assert_selector ".alert-danger", text: "choix a expiré"
      assert_field "Adresse de livraison ou de recherche des relais", with: "3 rue Fictive"
      assert_no_selector "#checkout-total"
    end
    assert_equal initial_orders, Order.count
  end

  test "keyboard navigation follows results and errors after reloads at 320px" do
    navigate_checkout(width: 320)
  end

  test "keyboard navigation follows results and errors after reloads at 390px" do
    navigate_checkout(width: 390)
  end

  test "native focus follows the complete checkout with JavaScript disabled at 390px" do
    navigate_checkout(width: 390, stimulus: false)
  ensure
    page.driver.browser.execute_cdp("Emulation.setScriptExecutionDisabled", value: false)
  end

  test "native focus follows the complete checkout with JavaScript disabled at 320px" do
    navigate_checkout(width: 320, stimulus: false)
  ensure
    page.driver.browser.execute_cdp("Emulation.setScriptExecutionDisabled", value: false)
  end

  private

  def navigate_checkout(width:, stimulus: true)
    PromotionCode.create!(code: "SYSTEMUI", fixed_amount_cents: 1, active: true)
    page.current_window.resize_to(width, 1000)
    add_cart
    page.driver.browser.execute_cdp("Emulation.setScriptExecutionDisabled", value: true) unless stimulus
    Delivery::HttpJson.stub(:new, ->(*) { flunk "Real delivery HTTP forbidden" }) do
      Stripe::StripeClient.stub(:new, ->(*) { flunk "Real Stripe client forbidden" }) do
        CommercialCheckoutUi.render_with(@fixture) do
          visit commercial_checkout_url
          assert_no_selector "[autofocus]"
          fill_guest
          if stimulus
            choose_pickup_point(keyboard: true)
          else
            find(:button, "Choisir mon Point Relais ou Locker").send_keys(:enter)
            assert_checkout_focus("checkout-errors")
            assert_text "Activez JavaScript pour ouvrir le sélecteur de points de retrait."
            assert_field "guest_street", with: "1 rue Fictive"
            choose "guest_mode_home"
            find("button[data-guest-checkout-target=search]").send_keys(:enter)
          end
          assert_checkout_focus("checkout-summary-heading")
          assert_selector "#checkout-total", text: stimulus ? "60,00 €" : "65,90 €"
          fill_in "Code promotionnel", with: "SYSTEMUI"
          find("button", text: "Appliquer", exact_text: true).send_keys(:enter)
          assert_checkout_focus("checkout-promotion-result")
          assert_text "SYSTEMUI appliqué"
          total = stimulus ? "63,49 €" : "65,89 €"
          assert_selector "#checkout-total", text: total
          assert_equal find("#guest_promotion_code").native.rect.height, find("button[value=apply]").native.rect.height
          assert_operator find("button[value=apply]").native.rect.height, :>=, 44
          find("button", text: "Actualiser le récapitulatif").send_keys(:enter)
          assert_checkout_focus("checkout-summary-heading")
          assert_button "Commander et payer #{total}"
          fill_in "Adresse de livraison ou de recherche des relais", with: "3 rue Fictive"
          # A submission without Stimulus must still reject the old selection.
          if stimulus
            assert_button "Actualiser le récapitulatif", disabled: true
            choose_pickup_point(keyboard: true)
            assert_checkout_focus("checkout-summary-heading")
          else
            find("button", text: "Actualiser le récapitulatif").send_keys(:enter)
            assert_checkout_focus("checkout-errors")
            assert_text "Vérifiez et confirmez à nouveau votre livraison"
            assert_no_selector "#checkout-total"
          end
          fill_in "Prénom", with: " "
          if stimulus
            choose_pickup_point(keyboard: true)
          else
            find("button[data-guest-checkout-target=search]").send_keys(:enter)
          end
          assert_checkout_focus("checkout-errors")
          find("#checkout-errors").send_keys(:tab)
          assert_selector "#checkout-errors a:focus"
          page.driver.browser.switch_to.active_element.send_keys(:enter)
          assert_selector "#guest_first_name:focus"
        end
      end
    end
  end

  def assert_checkout_focus(id)
    assert_selector "##{id}:focus"
    assert_selector "[autofocus]", count: 1
    assert page.evaluate_script("(() => { const r = document.getElementById('#{id}').getBoundingClientRect(); return r.top >= 0 && r.top < innerHeight })()"), "Focus outside viewport: #{id}"
    assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth"), "Horizontal overflow"
  end

  def add_cart
    visit shop_product_url(slug: @product.slug)
    fill_in "Quantité", with: 2
    click_button "Ajouter au panier"
    assert_current_path cart_path
    assert_selector "h1", text: "Votre panier"
  end

  def quoted_pickup_reference
    token = find("input[name=attempt_token]", visible: false).value
    CheckoutAttempt.uncached do
      CheckoutAttempt.find_by!(token:).commercial_quote_snapshot.dig("delivery", "selection", "service", "reference")
    end
  end

  def fill_guest
    fill_in "E-mail", with: "invite@example.test"
    fill_in "Prénom", with: "Alice"
    fill_in "guest_last_name", with: "Exemple"
    fill_in "Adresse de livraison ou de recherche des relais", with: "1 rue Fictive"
    fill_in "Code postal", with: "84000"
    fill_in "Commune", with: "Ville de test"
  end
end
