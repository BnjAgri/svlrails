import { Controller } from "@hotwired/stimulus"
import { Modal } from "bootstrap"

export default class extends Controller {
  static targets = ["dialog", "choice", "panel", "error"]

  async open(event) {
    const trigger = event.target.closest("[data-account-open]")
    if (!trigger || event.defaultPrevented || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return

    event.preventDefault()
    if (this.opening || this.dialogTarget.classList.contains("show")) return

    this.opening = true
    try {
      if (trigger.dataset.accountOpen === "checkout") {
        const form = trigger.form
        const checkout = this.application.getControllerForElementAndIdentifier(form.closest('[data-controller="guest-checkout"]'), "guest-checkout")
        await checkout.saveDraft(form, trigger)
      }
      this.opener = trigger
      this.destination = trigger.dataset.accountOpen
      this.showPanel("login")
      Modal.getOrCreateInstance(this.dialogTarget).show(trigger)
    } catch {
      const status = trigger.form.querySelector("[data-account-draft-status]")
      status.textContent = "La saisie n’a pas pu être sauvegardée. Réessayez pour vous connecter."
      status.focus()
    } finally {
      this.opening = false
    }
  }

  switch(event) {
    this.showPanel(event.currentTarget.dataset.kind)
    this.focus()
  }

  showPanel(kind) {
    this.kind = kind
    this.errorTarget.hidden = true
    this.choiceTargets.forEach(choice => choice.setAttribute("aria-pressed", String(choice.dataset.kind === kind)))
    this.panelTargets.forEach(panel => { panel.hidden = panel.dataset.kind !== kind })
  }

  get panel() {
    return this.panelTargets.find(panel => panel.dataset.kind === this.kind)
  }

  focus() {
    this.panel.querySelector('input:not([type="hidden"])')?.focus()
  }

  restoreFocus() {
    this.dialogTarget.querySelectorAll('input[type="password"]').forEach(input => { input.value = "" })
    this.opener?.focus()
  }

  async submit(event) {
    const form = event.target
    if (!form.matches("form[data-client-auth-form]")) return

    event.preventDefault()
    if (this.submitting) return

    this.submitting = true
    this.errorTarget.hidden = true
    const button = form.querySelector('[type="submit"]')
    const data = new FormData(form)
    data.set("account_destination", this.destination === "orders" ? "orders" : "")
    button.disabled = true
    try {
      const response = await fetch(form.action, {
        method: "POST",
        headers: { "X-SVL-Account-Modal": "1" },
        body: data
      })
      if (response.ok && response.headers.get("Content-Type")?.includes("application/json")) {
        const { location } = await response.json()
        window.location.assign(location)
        return
      }
      if (response.status === 429) {
        this.errorTarget.textContent = await response.text()
        this.errorTarget.hidden = false
        return
      }
      if (response.status !== 422) throw new Error()

      const html = new DOMParser().parseFromString(await response.text(), "text/html")
      const replacement = html.querySelector('main form[data-client-auth-form]')
      if (!replacement) throw new Error()
      form.replaceWith(replacement)
      if (!this.panel.hidden && this.dialogTarget.classList.contains("show")) {
        replacement.querySelector('[role="alert"]')?.focus()
      }
    } catch {
      this.errorTarget.textContent = "La connexion au site a échoué. Réessayez dans quelques instants."
      this.errorTarget.hidden = false
    } finally {
      this.submitting = false
      button.disabled = false
    }
  }
}
