import { Controller } from "@hotwired/stimulus"
import { trackUserAction } from "../utilities/api"

export default class extends Controller {
  static targets = ["content"]

  handleClick(event) {
    const modalHash = `#${this.element.id}`
    if (event.target.href?.includes(modalHash)) {
      trackUserAction("ApplicantOpenedHelpModal", {
        source: event.target.dataset.source,
        variant: event.target.dataset.variant || "income"
      })
      // reset the help modal src on mousedown to ensure the help modal src is reset to "/help"
      document.querySelector("#help_modal_content").src = event.target.dataset.helpUrl
    }
  }

  connect() {
    document.addEventListener("click", this.handleClick)
  }

  disconnect() {
    document.removeEventListener("click", this.handleClick)
  }
}
