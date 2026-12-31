import { describe, beforeEach, afterEach, it, expect, vi } from "vitest"
import StaleTabController from "@js/controllers/stale_tab_controller"

const tick = () => new Promise((resolve) => setTimeout(resolve, 0))

function dispatchFormSubmit() {
  const fetchRequest = { headers: {} }
  document.dispatchEvent(
    new CustomEvent("turbo:submit-start", { detail: { formSubmission: { fetchRequest } } })
  )
  return fetchRequest.headers["X-Expected-Flow-Id"]
}

describe("StaleTabController", () => {
  beforeEach(() => {
    localStorage.clear()
    vi.stubGlobal("Turbo", { visit: vi.fn() })
    window.Stimulus.register("stale-tab", StaleTabController)
  })

  afterEach(() => {
    localStorage.clear()
    document.body.removeAttribute("data-controller")
    document.body.removeAttribute("data-stale-tab-flow-id-value")
    document.body.removeAttribute("data-stale-tab-stale-tab-path-value")
    document.body.removeAttribute("data-stale-tab-cached")
  })

  // Setting attributes directly on the real <body> (rather than assigning
  // innerHTML containing a nested <body> tag, which jsdom silently drops)
  // mirrors how application.html.erb actually renders this controller.
  async function renderBody(flowId) {
    document.body.setAttribute("data-controller", "stale-tab")
    document.body.setAttribute("data-stale-tab-flow-id-value", flowId)
    document.body.setAttribute("data-stale-tab-stale-tab-path-value", "/activities/stale_tab")
    await tick()
  }

  async function reconnect() {
    document.body.removeAttribute("data-controller")
    await tick()
    document.body.setAttribute("data-controller", "stale-tab")
    await tick()
  }

  it("marks itself as the active flow on load", async () => {
    await renderBody("123")

    expect(localStorage.getItem("emmyActiveFlowId")).toBe("123")
    expect(Turbo.visit).not.toHaveBeenCalled()
  })

  it("claims ownership on load regardless of what was already in localStorage, covering any server-authorized flow transition", async () => {
    localStorage.setItem("emmyActiveFlowId", "456")
    await renderBody("123")

    expect(Turbo.visit).not.toHaveBeenCalled()
    expect(localStorage.getItem("emmyActiveFlowId")).toBe("123")
  })

  it("redirects immediately when another tab broadcasts a different active flow id", async () => {
    await renderBody("123")

    const otherTabChannel = new BroadcastChannel("emmy-stale-tab")
    localStorage.setItem("emmyActiveFlowId", "456")
    otherTabChannel.postMessage("456")

    await vi.waitFor(() => expect(Turbo.visit).toHaveBeenCalledWith("/activities/stale_tab"))
    otherTabChannel.close()
  })

  it("does not redirect itself when it receives its own broadcast echo", async () => {
    await renderBody("123")

    const otherTabChannel = new BroadcastChannel("emmy-stale-tab")
    otherTabChannel.postMessage("123")

    await tick()
    expect(Turbo.visit).not.toHaveBeenCalled()
    otherTabChannel.close()
  })

  it("attaches the expected-flow header to form submissions", async () => {
    await renderBody("123")

    expect(dispatchFormSubmit()).toBe("123")
  })

  describe("when Turbo caches this page (e.g. before navigating away)", () => {
    it("preserves the flow id attribute, so a later restore can still tag form submissions", async () => {
      await renderBody("123")

      document.dispatchEvent(new Event("turbo:before-cache"))

      expect(document.body.getAttribute("data-stale-tab-flow-id-value")).toBe("123")
      expect(document.body.hasAttribute("data-stale-tab-cached")).toBe(true)
    })
  })

  describe("when Turbo restores this page from its cache (e.g. pressing Back)", () => {
    it("still attaches the expected-flow header to a submission from the restored page", async () => {
      await renderBody("123")
      document.dispatchEvent(new Event("turbo:before-cache"))

      await reconnect()

      expect(dispatchFormSubmit()).toBe("123")
    })

    it("does not reclaim (or re-broadcast) ownership if another flow has since been claimed", async () => {
      await renderBody("123")
      document.dispatchEvent(new Event("turbo:before-cache"))

      // Another tab claimed a different flow while this page sat cached.
      localStorage.setItem("emmyActiveFlowId", "456")

      await reconnect()

      expect(Turbo.visit).toHaveBeenCalledWith("/activities/stale_tab")
      expect(localStorage.getItem("emmyActiveFlowId")).toBe("456")
    })

    it("still claims ownership normally if nothing else has changed", async () => {
      await renderBody("123")
      document.dispatchEvent(new Event("turbo:before-cache"))

      await reconnect()

      expect(Turbo.visit).not.toHaveBeenCalled()
      expect(localStorage.getItem("emmyActiveFlowId")).toBe("123")
    })
  })
})
