import { Controller } from "@hotwired/stimulus"

const sdkUrl = "https://api.mapbox.com/mapbox-gl-js/v3.35.0/mapbox-gl.js"
let sdkPromise

function loadMapbox() {
  if (window.mapboxgl) return Promise.resolve(window.mapboxgl)

  sdkPromise ||= new Promise((resolve, reject) => {
    const script = document.createElement("script")
    script.src = sdkUrl
    script.onload = () => resolve(window.mapboxgl)
    script.onerror = () => {
      script.remove()
      sdkPromise = undefined
      reject(new Error("Mapbox indisponible"))
    }
    document.head.append(script)
  })
  return sdkPromise
}

export default class extends Controller {
  static values = { token: String, points: Array }

  async connect() {
    const connection = this.connection = Symbol()
    try {
      const mapbox = await loadMapbox()
      if (this.connection !== connection || !mapbox?.supported()) return

      const bounds = new mapbox.LngLatBounds()
      this.pointsValue.forEach(({ coordinates }) => bounds.extend(coordinates))
      this.element.hidden = false
      const map = this.map = new mapbox.Map({
        container: this.element,
        accessToken: this.tokenValue,
        style: "mapbox://styles/mapbox/streets-v12",
        center: bounds.getCenter(),
        interactive: false
      })
      const hideUnavailableMap = () => this.removeMap()
      map.once("error", hideUnavailableMap)
      map.once("load", () => {
        map.off("error", hideUnavailableMap)
        this.element.dataset.ready = ""
      })

      for (const point of this.pointsValue) {
        const marker = point.market ? this.marketMarker(mapbox, point) : new mapbox.Marker({ color: "#005553" })
        marker.setLngLat(point.coordinates).addTo(map)
        marker.getElement().setAttribute("aria-label", point.name)
      }

      const fitMarkers = () => {
        if (!this.map) return
        map.resize()
        map.fitBounds(bounds, { padding: 36, maxZoom: 14, duration: 0 })
      }
      fitMarkers()
      this.resizeObserver = new ResizeObserver(fitMarkers)
      this.resizeObserver.observe(this.element)
    } catch {
      if (this.connection === connection) this.removeMap()
    }
  }

  marketMarker(mapbox, point) {
    const element = document.createElement("button")
    element.type = "button"
    element.className = "svl-market-marker"

    const content = document.createElement("div")
    for (const [tag, text] of [["strong", point.name], ["p", point.address], ["p", point.hours], ["p", "Repère du marché"]]) {
      const line = document.createElement(tag)
      line.textContent = text
      content.append(line)
    }
    const link = document.createElement("a")
    link.href = point.directions_url
    link.textContent = "Itinéraire vers le marché"
    content.append(link)

    const popup = new mapbox.Popup({ anchor: "center" }).setDOMContent(content)
    return new mapbox.Marker({ element }).setPopup(popup)
  }

  disconnect() {
    this.removeMap()
  }

  removeMap() {
    this.connection = undefined
    this.resizeObserver?.disconnect()
    this.map?.remove()
    this.map = undefined
    delete this.element.dataset.ready
    this.element.hidden = true
  }
}
