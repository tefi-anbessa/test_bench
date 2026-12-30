import { Controller } from "@hotwired/stimulus"

// Shows and hides a collapsible card's content (components/_collapsible).
// Bootstrap supplies only the CSS: .collapse hides the content unless it
// also has .show. Clicking the header toggles .show, the header's
// aria-expanded, and the chevron icon's expanded/collapsed class.
export default class extends Controller {
  static targets = ["header", "content", "icon"]

  connect() {
    this.render(this.contentTarget.classList.contains("show"))
  }

  toggle() {
    this.render(!this.contentTarget.classList.contains("show"))
  }

  render(expanded) {
    this.contentTarget.classList.toggle("show", expanded)
    this.headerTarget.setAttribute("aria-expanded", expanded)
    if (this.hasIconTarget) {
      this.iconTarget.classList.toggle("expanded", expanded)
      this.iconTarget.classList.toggle("collapsed", !expanded)
    }
  }
}
