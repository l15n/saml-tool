import { Controller } from "@hotwired/stimulus"

// Choosing a known user fills the NameID, its format and the claim rows.
export default class extends Controller {
  static targets = ["select", "nameId", "nameIdFormat"]
  static values = { users: Object }

  pick() {
    const user = this.usersValue[this.selectTarget.value]
    if (!user) return
    this.nameIdTarget.value = user.name_id
    if (user.name_id_format) this.nameIdFormatTarget.value = user.name_id_format
    this.dispatch("fill", { target: document, prefix: "attrs", detail: { attributes: user.attribute_list } })
  }
}
