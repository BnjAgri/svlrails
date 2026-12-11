import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  translatedFields = new WeakSet()

  translate({ target: field }) {
    const validity = field.validity
    if (!validity || validity.customError) return

    field.setCustomValidity(this.message(field, validity))
    this.translatedFields.add(field)
  }

  clear({ target: field }) {
    if (!this.translatedFields.delete(field)) return

    field.setCustomValidity("")
  }

  message(field, validity) {
    if (validity.valueMissing) return "Ce champ est obligatoire."
    if (validity.typeMismatch && field.type === "email") return "Saisissez une adresse e-mail valide."
    if (validity.patternMismatch && field.title) return field.title
    if (validity.rangeUnderflow) return `Saisissez une valeur supérieure ou égale à ${field.min}.`
    if (validity.rangeOverflow) return `Saisissez une valeur inférieure ou égale à ${field.max}.`

    return "Vérifiez le format ou la valeur de ce champ."
  }
}
