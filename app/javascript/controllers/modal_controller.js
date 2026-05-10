import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["backdrop"]

  connect() {
    this.element.classList.add("open")
    this.keyHandler = (event) => {
      if (event.key === "Escape") this.close()
    }
    document.addEventListener("keydown", this.keyHandler)
  }

  disconnect() {
    document.removeEventListener("keydown", this.keyHandler)
  }

  close() {
    this.element.remove()
  }

  closeOnBackdrop(event) {
    if (event.target === this.element) this.close()
  }
}
