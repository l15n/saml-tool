import { Controller } from "@hotwired/stimulus"

// Attribute rows: add a blank row, or replace all rows (used by the user picker).
export default class extends Controller {
  static targets = ["list", "template"]

  add() {
    return this.#append()
  }

  // Event detail: { attributes: [{ name, values, name_format, xsi_type }] }
  fill(event) {
    this.listTarget.innerHTML = ""
    const attrs = event.detail.attributes || []
    attrs.forEach((a) => {
      const row = this.#append()
      row.querySelector("[name$='[name]']").value = a.name || ""
      row.querySelector("[name$='[values]']").value = (a.values || []).join("\n")
      row.querySelector("[name$='[name_format]']").value = a.name_format || ""
      row.querySelector("[name$='[xsi_type]']").value = a.xsi_type || ""
    })
    this.#append()
    this.#append()
  }

  #append() {
    const index = this.listTarget.children.length
    this.listTarget.insertAdjacentHTML("beforeend", this.templateTarget.innerHTML.replaceAll("NEW_INDEX", index))
    return this.listTarget.lastElementChild
  }
}
