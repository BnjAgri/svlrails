import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["content", "formatted", "toolbar"]

  connect() {
    this.toolbarTarget.hidden = false
  }

  insertHeading() {
    const field = this.contentTarget
    let before = field.value.slice(0, field.selectionStart)
    let after = field.value.slice(field.selectionEnd)
    let title = "Votre intertitre"

    if (this.formattedTarget.checked) {
      // Only insert at an existing block boundary. Preserve the imported HTML verbatim.
      const atBoundary = field.selectionStart === field.selectionEnd &&
        (!before.trim() || /<\/(?:p|h[23]|ul|ol|blockquote)>\s*$/i.test(before)) &&
        (!after.trim() || /^\s*<(?:p|h[23]|ul|ol|blockquote)\b/i.test(after))
      if (!atBoundary) {
        before = field.value
        after = ""
      }
    } else {
      const selection = field.value.slice(field.selectionStart, field.selectionEnd).trim()
      if (selection) {
        title = selection.replace(/\s+/g, " ")
      } else {
        before = field.value
        after = ""
      }
      before = this.formatParagraphs(before)
      after = this.formatParagraphs(after)
      this.formattedTarget.checked = true
    }

    const headingStart = `${before}${before ? "\n" : ""}<h2><strong>`
    const escapedTitle = this.escapeHtml(title)
    field.value = `${headingStart}${escapedTitle}</strong></h2>${after ? "\n" : ""}${after}`
    field.focus()
    field.setSelectionRange(headingStart.length, headingStart.length + escapedTitle.length)
  }

  formatParagraphs(text) {
    return text.trim().split(/\n{2,}/).filter(Boolean).map(paragraph =>
      `<p>${this.escapeHtml(paragraph).replace(/\n/g, "<br>\n")}</p>`
    ).join("\n")
  }

  escapeHtml(text) {
    const element = document.createElement("span")
    element.textContent = text
    return element.innerHTML
  }
}
