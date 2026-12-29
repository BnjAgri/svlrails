import { Controller } from "@hotwired/stimulus"

const pickerScriptUrl = "https://embed.sendcloud.sc/spp/1.0.0/api.min.js"
let pickerScript

function loadPickupPicker() {
  if (window.sendcloud?.servicePoints) return Promise.resolve(window.sendcloud.servicePoints)

  pickerScript ||= new Promise((resolve, reject) => {
    const script = document.createElement("script")
    script.src = pickerScriptUrl
    script.onload = () => resolve(window.sendcloud?.servicePoints)
    script.onerror = () => {
      script.remove()
      pickerScript = undefined
      reject(new Error("Le sélecteur Sendcloud ne répond pas."))
    }
    document.head.append(script)
  })
  return pickerScript
}

// The server supplies the amounts and the payment submission stays a native POST.
export default class extends Controller {
  static targets = ["search", "progress", "summary", "notice", "changePickup", "apply", "refresh", "payment", "token", "promotion", "suggestion"]
  static values = { pickupKey: String, quoteUrl: String }

  revision = 0

  connect() {
    this.updateSearchButton()
  }

  updateSearchButton() {
    const home = this.searchTarget.form.elements["guest[mode]"].value === "home"
    const retryHome = this.searchTarget.dataset.retryHome === "true"
    this.searchTarget.hidden = home && !retryHome && this.searchTarget.dataset.verifyHome !== "true"
    this.searchTarget.textContent = home
      ? (retryHome ? "Réessayer la vérification" : "Vérifier la livraison à domicile")
      : "Choisir mon Point Relais ou Locker"
  }

  disconnect() {
    clearTimeout(this.searchTimer)
    this.revision++
    this.closePickup()
  }

  closePickup() {
    this.openPicker?.close()
    this.openPicker = undefined
  }

  async saveDraft(form, trigger) {
    clearTimeout(this.searchTimer)
    this.revision++
    const data = new FormData(form, trigger)
    await this.pending
    const response = await fetch(trigger.formAction, {
      method: "POST",
      headers: { "X-SVL-Account-Modal": "1" },
      body: data
    })
    if (response.status !== 204) throw new Error()
  }

  recordDeliveryChoice() {
    const chosen = this.searchTarget.form.elements["delivery_chosen"]
    if (chosen) chosen.value = "1"
    const mode = this.searchTarget.form.elements["guest[mode]"].value
    document.dispatchEvent(new CustomEvent("svl:shipping", { detail: mode }))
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
      this.tokenTargets.forEach(input => { input.value = "" })
      this.applyTargets.concat(this.refreshTargets).forEach(button => { button.disabled = true })
    }

    if (field !== "guest[promotion_code]") {
      this.searchTarget.dataset.retryHome = "false"
      this.searchTarget.dataset.verifyHome = "false"
    }
    this.updateSearchButton()

    const form = event.target.form
    if (field === "guest[mode]") {
      this.recordDeliveryChoice()
      this.suggestionTargets.forEach(item => { item.hidden = true })
    } else if (this.hasSuggestionTarget && this.suggestionTarget.querySelector("#pickup_candidate_token")) {
      this.suggestionTarget.hidden = true
    }
    if (form.elements["guest[mode]"].value === "home" && field !== "guest[promotion_code]") {
      this.searchTimer = setTimeout(() => {
        if (form.checkValidity()) this.refresh(form, this.searchTarget, { automatic: true })
      }, 450)
    }
  }

  update(event) {
    const button = event.submitter || this.searchTarget
    if (this.paymentTargets.includes(button) || button.dataset.accountOpen === "checkout") return

    event.preventDefault()
    clearTimeout(this.searchTimer)
    const relay = event.target.elements["guest[mode]"].value === "relay"
    if (relay && (button === this.searchTarget || this.changePickupTargets.includes(button))) {
      this.choosePickup(event.target, button)
      return
    }
    this.refresh(event.target, button, { automatic: false })
  }

  async choosePickup(form, button) {
    if (this.openingPicker || this.openPicker) return
    document.dispatchEvent(new CustomEvent("svl:shipping", { detail: "relay" }))
    if (!this.pickupKeyValue) {
      this.progressTarget.textContent = "Le sélecteur de points de retrait est indisponible. Réessayez plus tard."
      return
    }

    const revision = ++this.revision
    this.openingPicker = true
    this.progressTarget.textContent = "Ouverture du sélecteur de points de retrait…"
    const restoreFocus = (message = "") => {
      this.openPicker = undefined
      if (revision !== this.revision) return
      this.progressTarget.textContent = message
      button.focus()
    }

    try {
      const picker = await loadPickupPicker()
      if (revision !== this.revision) return
      this.openPicker = picker
      picker.open({
        apiKey: this.pickupKeyValue,
        country: form.elements["guest[country_code]"].value.toLowerCase(),
        language: "fr-fr",
        postalCode: form.elements["guest[postcode]"].value.trim(),
        city: form.elements["guest[city]"].value.trim(),
        carriers: "mondial_relay"
      }, point => {
        this.openPicker = undefined
        if (revision !== this.revision) return
        const reference = String(point?.id ?? "")
        if (!/^[0-9]{1,20}$/.test(reference)) {
          restoreFocus("Le point de retrait est introuvable. Choisissez-en un autre.")
          return
        }
        this.refresh(form, button, { automatic: false, pickupReference: reference })
      }, errors => {
        restoreFocus(errors?.includes("Closed") ? "" : "Le sélecteur de points de retrait ne répond pas. Réessayez.")
      })
      if (this.openPicker) this.progressTarget.textContent = ""
    } catch {
      restoreFocus("Le sélecteur de points de retrait ne répond pas. Réessayez.")
    } finally {
      this.openingPicker = false
    }
  }

  refresh(form, button, { automatic, pickupReference }) {
    const revision = ++this.revision
    const formAction = button.hasAttribute("formaction") ? button.formAction : form.action
    const action = pickupReference ? this.quoteUrlValue : formAction
    const data = new FormData(form, button)
    if (pickupReference) data.set("pickup_reference", pickupReference)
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
      if (response.status === 429) {
        this.progressTarget.textContent = await response.text()
        return
      }
      if (!response.ok && response.status !== 422) throw new Error()

      const html = new DOMParser().parseFromString(await response.text(), "text/html")
      if (revision !== this.revision) return
      const checkout = html.querySelector('[data-controller="guest-checkout"]')
      if (!checkout) throw new Error()

      const mode = checkout.querySelector("[data-delivery-kind]")?.dataset.deliveryKind
      if (response.ok && mode) {
        document.dispatchEvent(new CustomEvent("svl:shipping", { detail: mode === "home" ? "home" : "relay" }))
        const selectedPickup = pickupReference || ["confirm_previous_pickup", "resume_pickup"].includes(data.get("quote_action"))
        if (selectedPickup) {
          document.dispatchEvent(new CustomEvent("svl:pickup", { detail: mode }))
        }
      }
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
        if (pickupReference && destination?.id === "checkout-summary-heading") {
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
