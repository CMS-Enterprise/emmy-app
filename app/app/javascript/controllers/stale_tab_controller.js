import { Controller } from "@hotwired/stimulus"

const STORAGE_KEY = "emmyActiveFlowId"
const CHANNEL_NAME = "emmy-stale-tab"

export default class extends Controller {
  static values = { flowId: String, staleTabPath: String }

  connect() {
    if (!this.flowIdValue ||
      document.documentElement.hasAttribute("data-turbo-preview")) return

    this.channel = new BroadcastChannel(CHANNEL_NAME)
    this.channel.addEventListener("message", this.handleBroadcast)
    document.addEventListener("turbo:submit-start", this.attachExpectedFlowHeader)
    document.addEventListener("turbo:before-cache", this.markCached)

    if (this.element.hasAttribute("data-stale-tab-cached")) {
      this.element.removeAttribute("data-stale-tab-cached")
      this.verifyRestoredOwnership()
    } else {
      this.claimActive()
    }
  }

  disconnect() {
    this.channel?.close()
    document.removeEventListener("turbo:submit-start", this.attachExpectedFlowHeader)
    document.removeEventListener("turbo:before-cache", this.markCached)
  }

  // Fires in *other* tabs the instant any tab announces a new active flow.
  // This is the only place a redirect happens: an already open tab reacting
  // to a live announcement that it's been superseded. A freshly loaded page
  // never redirects itself, so a stale page can never "reclaim" ownership
  // back from the real active flow's own load.
  handleBroadcast = (event) => {
    const activeFlowId = localStorage.getItem(STORAGE_KEY)

    if (event.data !== this.flowIdValue && event.data == activeFlowId) {
      Turbo.visit(this.staleTabPathValue)
    }
  }

  verifyRestoredOwnership() {
    const activeFlowId = localStorage.getItem(STORAGE_KEY)

    if (activeFlowId && activeFlowId !== this.flowIdValue) {
      Turbo.visit(this.staleTabPathValue)
      return
    }

    this.claimActive()
  }

  claimActive() {
    localStorage.setItem(STORAGE_KEY, this.flowIdValue)
    this.channel.postMessage(this.flowIdValue)
  }

  // Defense in depth, the flow id itself is never removed from the DOM
  // (see markCached below), so this stays attached even on a page restored
  // from cache.
  attachExpectedFlowHeader = (event) => {
    event.detail.formSubmission.fetchRequest.headers["X-Expected-Flow-Id"] = this.flowIdValue
  }

  // Mark this page, without touching the flow id, which
  // attachExpectedFlowHeader still needs. A later restore
  // of this exact cached snapshot knows to run the stricter,
  // comparison based check above instead of claiming blindly.
  markCached = () => {
    this.element.setAttribute("data-stale-tab-cached", "")
  }
}
