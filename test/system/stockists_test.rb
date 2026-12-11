require "application_system_test_case"

class StockistsSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "an admin adds and hides a confirmed point and the mobile list updates" do
    previous_token = ENV["MAPBOX_ACCESS_TOKEN"]
    ENV["MAPBOX_ACCESS_TOKEN"] = "pk.recette"
    Stockist.create!(name: "Comptoir de démonstration", address: "1 rue de l’Exemple 84400", city: "Apt",
      latitude: 43.876, longitude: 5.396, visible: true)
    Stockist.create!(name: "Point sans coordonnées", address: "2 rue de l’Exemple 84210", city: "Pernes-les-Fontaines", visible: true)
    page.current_window.resize_to(390, 844)
    page.driver.browser.execute_cdp("Network.enable")
    page.driver.browser.execute_cdp("Network.setBlockedURLs", urls: [ "https://api.mapbox.com/*" ])
    mapbox_script = install_mapbox_test_double
    sign_in users(:admin)
    visit admin_root_url
    click_link "Points de vente"
    click_link "Ajouter un point de vente"
    fill_in "Nom", with: "Épicerie de démonstration"
    fill_in "Adresse et code postal", with: "12 rue de l’Exemple 84210"
    fill_in "Commune", with: "Pernes-les-Fontaines"
    fill_in "Latitude", with: "43.9968"
    fill_in "Longitude", with: "5.0505"
    assert_unchecked_field "Adresse confirmée, visible sur le site"
    check "Adresse confirmée, visible sur le site"
    click_button "Enregistrer"
    assert_text "Point de vente ajouté."

    visit stockists_url
    assert_selector "main h3", text: "Épicerie de démonstration"
    assert_selector "main h3", text: "Comptoir de démonstration"
    assert_selector "main h3", text: "Point sans coordonnées"
    assert_text "12 rue de l’Exemple 84210 Pernes-les-Fontaines"
    assert_selector ".mapboxgl-marker", count: 3
    assert_selector ".mapboxgl-marker[aria-label='Épicerie de démonstration']"
    assert_selector ".svl-stockists-map[data-fitted-bounds='[[5.055401,43.998402],[5.396,43.876],[5.0505,43.9968]]']"
    find(".svl-market-marker").click
    within ".mapboxgl-popup" do
      assert_text "Tous les samedis de 8 h à 12 h 30"
      assert_link "Itinéraire vers le marché"
    end
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

    visit admin_stockists_url
    within "li", text: "Épicerie de démonstration" do
      click_link "Modifier"
    end
    fill_in "Adresse et code postal", with: "14 rue de l’Exemple 84210"
    uncheck "Adresse confirmée, visible sur le site"
    click_button "Enregistrer"
    assert_text "Point de vente mis à jour."
    within "li", text: "Épicerie de démonstration" do
      assert_text "Masqué"
      assert_text "14 rue de l’Exemple 84210"
    end

    visit stockists_url
    assert_no_text "Épicerie de démonstration"
    assert_selector "main h3", text: "Comptoir de démonstration"
    assert_selector ".mapboxgl-marker[aria-label='Comptoir de démonstration']", count: 1
    assert_no_selector ".mapboxgl-marker[aria-label='Épicerie de démonstration']"
    assert_selector ".svl-stockists-map[data-fitted-bounds='[[5.055401,43.998402],[5.396,43.876]]']"

    visit admin_stockists_url
    within "li", text: "Comptoir de démonstration" do
      click_link "Modifier"
    end
    dismiss_confirm(/Comptoir de démonstration/) { click_button "Supprimer ce point de vente" }
    assert_button "Enregistrer"
    accept_confirm(/Comptoir de démonstration/) { click_button "Supprimer ce point de vente" }
    assert_current_path admin_stockists_path
    assert_text "Point de vente supprimé."
    assert_no_text "Comptoir de démonstration"
    visit stockists_url
    assert_no_selector "main h3", text: "Comptoir de démonstration"
    assert_no_selector ".mapboxgl-marker[aria-label='Comptoir de démonstration']"
    assert_selector ".mapboxgl-marker", count: 1

    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: mapbox_script)
    mapbox_script = nil
    visit stockists_url
    assert_selector "main h3", text: "Point sans coordonnées"
    assert_selector "main h2", text: "Spiruline Ventoux Luberon — Marché de Pernes-les-Fontaines"
    assert_no_selector ".svl-stockists-map"
  ensure
    ENV["MAPBOX_ACCESS_TOKEN"] = previous_token
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: mapbox_script) if mapbox_script
    page.driver.browser.execute_cdp("Network.setBlockedURLs", urls: [])
    page.current_window.resize_to(1400, 1000)
  end

  private

  def install_mapbox_test_double
    result = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)
      window.mapboxgl = {
        supported: () => true,
        LngLatBounds: class {
          points = [];
          extend(point) { this.points.push(point); }
          getCenter() { return this.points[0]; }
        },
        Map: class {
          constructor({ container }) { this.container = container; }
          resize() {}
          fitBounds(bounds) { this.container.dataset.fittedBounds = JSON.stringify(bounds.points); }
          once(event, handler) { if (event === "load") queueMicrotask(handler); }
          off() {}
          remove() { this.container.replaceChildren(); }
        },
        Marker: class {
          constructor({ element }) {
            this.element = element || document.createElement("span");
            if (!element) this.element.style.cssText = "display:inline-block;width:1em;height:1em";
          }
          setLngLat() { return this; }
          setPopup(popup) { this.popup = popup; return this; }
          addTo(map) {
            this.element.classList.add("mapboxgl-marker");
            if (this.popup) this.element.addEventListener("click", () => map.container.append(this.popup.element));
            map.container.append(this.element);
            return this;
          }
          getElement() { return this.element; }
        },
        Popup: class {
          setDOMContent(content) {
            this.element = content;
            this.element.classList.add("mapboxgl-popup");
            return this;
          }
        }
      };
    JS
    result.fetch("identifier")
  end
end
