// The flow id StaleTabController (see stale_tab_controller.js) stamps onto
// Turbo form submissions via the X-Expected-Flow-Id header, so the server
// can refuse a request if another tab has since replaced this session's
// flow. Requests made with a raw fetch() bypass that Stimulus listener
// entirely, so anything that writes data outside of a Turbo form submission
// (e.g. direct uploads) needs to attach this header itself.
export default class ExpectedFlow {
  static get id(): string | null {
    return document.body.dataset.staleTabFlowIdValue || null
  }
}
