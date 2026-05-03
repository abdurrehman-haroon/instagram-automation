import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["item"]

  connect() {
    setTimeout(() => {
      this.itemTargets.forEach((item) => item.remove())
    }, 4000)
  }
}
