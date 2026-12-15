import { Controller } from "@hotwired/stimulus"

const STORAGE_KEY = "emmyActiveFlowId"
const CHANNEL_NAME = "emmy-stale-tab"

export default class extends Controller {
  static values = { flowId: String, staleTabPath: String }

  connect() {
    if (!this.flowIdValue) return

    this.channel = new BroadcastChannel(CHANNEL_NAME)
    this.channel.addEventListener("message", this.handleBroadcast)
    document.addEventListener("turbo:submit-start", this.attachExpectedFlowHeader)
    document.addEventListener("turbo:before-cache", this.invalidateBeforeCache)

    this.claimActive()
  }

  disconnect() {
    this.channel?.close()
    document.removeEventListener("turbo:submit-start", this.attachExpectedFlowHeader)
    document.removeEventListener("turbo:before-cache", this.invalidateBeforeCache)
  }

  // Fires in *other* tabs the instant any tab announces a new active flow.
  // This is the only place a redirect happens: an already open tab reacting
  // to a live announcement that it's been superseded. A freshly loaded page
  // never redirects itself, so a stale page can never "reclaim" ownership
  // back from the real active flow's own load.
  handleBroadcast = (event) => {
    if (event.data !== this.flowIdValue) Turbo.visit(this.staleTabPathValue)
  }

  claimActive() {
    localStorage.setItem(STORAGE_KEY, this.flowIdValue)
    this.channel.postMessage(this.flowIdValue)
  }

  // Defense in depth for a submission that races a broadcast triggered
  // redirect (or happens before this controller's connect() runs): stamp
  // every Turbo form submission with the flow id this page was rendered
  // for, so the server can refuse to act on a request from an
  // already superseded tab even if the client-side check above didn't
  // catch it in time.
  attachExpectedFlowHeader = (event) => {
    event.detail.formSubmission.fetchRequest.headers["X-Expected-Flow-Id"] = this.flowIdValue
  }
  invalidateBeforeCache = () => {
    this.element.removeAttribute("data-stale-tab-flow-id-value")
  }
}
