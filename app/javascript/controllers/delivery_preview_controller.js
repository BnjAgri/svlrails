import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["results", "choose", "notice"]

  invalidate() {
    this.chooseTargets.forEach(button => { button.disabled = true })
    this.resultsTarget.hidden = true
    this.noticeTarget.hidden = false
  }
}
