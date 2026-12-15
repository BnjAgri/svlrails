import { Controller } from "@hotwired/stimulus"
import { Tooltip } from "bootstrap"

export default class extends Controller {
  connect() {
    this.tooltip = new Tooltip(this.element, { placement: "bottom", animation: false })
  }

  disconnect() {
    this.tooltip.dispose()
  }

  hide() {
    this.tooltip.hide()
  }
}
