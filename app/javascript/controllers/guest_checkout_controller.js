import { Controller } from "@hotwired/stimulus"

// Financial values always come from the server-rendered CommercialQuote.
export default class extends Controller {
  static targets = ["listing", "summary", "notice", "choose", "apply", "refresh", "confirm", "token", "promotion"]

  invalidate(event) {
    if (event.target.name === "terms_accepted") return
    this.summaryTarget.hidden = true
    this.noticeTarget.hidden = false
    this.promotionTargets.forEach(message => { message.hidden = true })
    this.confirmTargets.forEach(button => { button.disabled = true })
    const deliveryChanged = !["guest[email]", "guest[promotion_code]"].includes(event.target.name)
    if (deliveryChanged) {
      this.listingTarget.hidden = true
      this.chooseTargets.forEach(button => { button.disabled = true })
      this.tokenTargets.forEach(input => { input.value = "" })
      this.applyTargets.concat(this.refreshTargets).forEach(button => { button.disabled = true })
    }
  }
}
