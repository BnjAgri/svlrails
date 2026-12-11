module SendcloudPickerBrowser
  def open_pickup_picker(button: "Choisir mon Point Relais ou Locker", keyboard: false)
    page.execute_script(<<~JS)
      const checkout = document.querySelector('[data-controller="guest-checkout"]')
      checkout.dataset.guestCheckoutPickupKeyValue = 'test-public-key'
      delete checkout.dataset.testPickerOpen
      window.sendcloud = { servicePoints: {
        open(options, success, failure) {
          window.testPicker = { options, success, failure }
          checkout.dataset.testPickerOpen = 'true'
        },
        close() {}
      } }
    JS
    opener = find(:button, button, exact: true)
    keyboard ? opener.send_keys(:enter) : opener.click
    assert_selector '[data-test-picker-open="true"]'
  end

  def choose_pickup_point(reference: "000042", **options)
    open_pickup_picker(**options)
    page.execute_script("window.testPicker.success({ id: arguments[0], name: 'Nom envoyé par le navigateur' })", reference)
  end
end
