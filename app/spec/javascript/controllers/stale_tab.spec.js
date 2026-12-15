import { describe, beforeEach, afterEach, it, expect, vi } from "vitest"
import StaleTabController from "@js/controllers/stale_tab_controller"

const tick = () => new Promise((resolve) => setTimeout(resolve, 0))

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
    document.body.removeAttribute("data-stale-tab-force-sync-value")
  })

  // Setting attributes directly on the real <body> (rather than assigning
  // innerHTML containing a nested <body> tag, which jsdom silently drops)
  // mirrors how application.html.erb actually renders this controller.
  async function renderBody(flowId, { forceSync = false } = {}) {
    document.body.setAttribute("data-controller", "stale-tab")
    document.body.setAttribute("data-stale-tab-flow-id-value", flowId)
    document.body.setAttribute("data-stale-tab-stale-tab-path-value", "/activities/stale_tab")
    document.body.setAttribute("data-stale-tab-force-sync-value", forceSync)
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

  it("does not reclaim ownership when Turbo restores this page from its cache (e.g. pressing Back)", async () => {
    await renderBody("123")
    expect(localStorage.getItem("emmyActiveFlowId")).toBe("123")

    document.dispatchEvent(new Event("turbo:before-cache"))
    expect(document.body.hasAttribute("data-stale-tab-flow-id-value")).toBe(false)

    localStorage.setItem("emmyActiveFlowId", "456")
    document.body.removeAttribute("data-controller")
    await tick()
    document.body.setAttribute("data-controller", "stale-tab")
    await tick()

    expect(Turbo.visit).not.toHaveBeenCalled()
    expect(localStorage.getItem("emmyActiveFlowId")).toBe("456")
  })
})
