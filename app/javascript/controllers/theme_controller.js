import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["toggle"]

  connect() {
    const saved = localStorage.getItem("theme")
    if (saved === "dark") document.body.classList.add("theme-dark")
    this.sync()
  }

  toggle() {
    document.body.classList.toggle("theme-dark")
    localStorage.setItem("theme", document.body.classList.contains("theme-dark") ? "dark" : "light")
    this.sync()
  }

  sync() {
    if (!this.hasToggleTarget) return
    this.toggleTarget.textContent = document.body.classList.contains("theme-dark") ? "Light" : "Dark"
  }
}
