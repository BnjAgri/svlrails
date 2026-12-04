import { Controller } from "@hotwired/stimulus"

// The server supplies the amounts and the payment submission stays a native POST.
export default class extends Controller {
  static targets = ["search", "progress", "listing", "summary", "notice", "choose", "apply", "refresh", "payment", "token", "promotion"]

  revision = 0

  connect() {
    this.updateSearchButton()
  }

  updateSearchButton() {
    const home = this.searchTarget.form.elements["guest[mode]"].value === "home"
    this.searchTarget.hidden = home && this.searchTarget.dataset.retryHome !== "true"
    this.searchTarget.textContent = home ? "Réessayer la vérification" : "Choisir mon Point Relais ou Locker"
  }

  disconnect() {
    clearTimeout(this.searchTimer)
    this.revision++
  }

  invalidate(event) {
    const field = event.target.name
    if (!field?.startsWith("guest[")) return

    this.revision++
    clearTimeout(this.searchTimer)
    this.summaryTarget.hidden = true
    this.noticeTarget.hidden = false
    this.progressTarget.textContent = ""
    this.promotionTargets.forEach(message => { message.hidden = true })
    this.paymentTargets.forEach(button => { button.disabled = true })

    if (!["guest[email]", "guest[promotion_code]"].includes(field)) {
      this.listingTarget.hidden = true
      this.chooseTargets.forEach(button => { button.disabled = true })
      this.tokenTargets.forEach(input => { input.value = "" })
      this.applyTargets.concat(this.refreshTargets).forEach(button => { button.disabled = true })
    }

    if (field !== "guest[promotion_code]") this.searchTarget.dataset.retryHome = "false"
    this.updateSearchButton()

    const form = event.target.form
    if (form.elements["guest[mode]"].value === "home" && field !== "guest[promotion_code]") {
      this.searchTimer = setTimeout(() => {
        if (form.checkValidity()) this.refresh(form, this.searchTarget, { automatic: true })
      }, 450)
    }
  }

  update(event) {
    const button = event.submitter || this.searchTarget
    if (this.paymentTargets.includes(button)) return

    event.preventDefault()
    clearTimeout(this.searchTimer)
    this.refresh(event.target, button, { automatic: false })
  }

  refresh(form, button, { automatic }) {
    const revision = ++this.revision
    const pickupSelected = this.chooseTargets.includes(button)
    const action = button.hasAttribute("formaction") ? button.formAction : form.action
    const data = new FormData(form, button)
    this.paymentTargets.forEach(payment => { payment.disabled = true })
    this.progressTarget.textContent = "Vérification en cours…"

    // Let the server finish the preceding quote before writing a newer one.
    this.pending = (this.pending || Promise.resolve()).then(async () => {
      if (revision !== this.revision) return
      const response = await fetch(action, { method: "POST", body: data })
      if (revision !== this.revision) return
      if (response.redirected) {
        window.location.assign(response.url)
        return
      }
      if (!response.ok && response.status !== 422) throw new Error()

      const html = new DOMParser().parseFromString(await response.text(), "text/html")
      if (revision !== this.revision) return
      const checkout = html.querySelector('[data-controller="guest-checkout"]')
      if (!checkout) throw new Error()

      const active = document.activeElement
      const destination = checkout.querySelector("[autofocus]")
      if (automatic && active?.id && !checkout.querySelector("#checkout-errors")) {
        destination?.removeAttribute("autofocus")
        checkout.querySelector("#checkout-summary").setAttribute("aria-live", "polite")
        this.element.replaceWith(checkout)
        const current = document.getElementById(active.id)
        current?.focus({ preventScroll: true })
        if (current && active.selectionStart != null) {
          current.setSelectionRange(active.selectionStart, active.selectionEnd)
        }
        checkout.querySelector('[data-guest-checkout-target="progress"]').textContent = "Livraison et total actualisés."
      } else {
        this.element.replaceWith(checkout)
        if (pickupSelected && destination?.id === "checkout-summary-heading") {
          destination.focus({ preventScroll: true })
          destination.scrollIntoView({ block: "start", behavior: "instant" })
        } else {
          destination?.focus()
        }
      }
    }).catch(() => {
      if (revision !== this.revision) return
      this.progressTarget.textContent = "La vérification a échoué. Réessayez."
      this.searchTarget.dataset.retryHome = "true"
      this.updateSearchButton()
    })
  }
}
