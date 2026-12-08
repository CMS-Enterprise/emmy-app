import { describe, beforeEach, it, expect } from "vitest"
import HelpController from "@js/controllers/help"
import { trackUserAction } from "@js/utilities/api"

describe("HelpController", () => {
  beforeEach(() => {
    document.body.innerHTML = `
      <div id="help-modal" data-controller="help"></div>
      <div id="ce-help-modal" data-controller="help"></div>
      <turbo-frame id="help_modal_content"></turbo-frame>
      <a href="#help-modal" data-source="nav">Help</a>
      <a href="#ce-help-modal" data-source="nav" data-variant="ce" data-help-url="/activities/help" data-frame-id="ce_help_modal_content">Help</a>
    `

    window.Stimulus.register("help", HelpController)
  })

  it("tracks the income variant by default and resets the shared turbo frame", () => {
    document.querySelector('a[href="#help-modal"]').click()

    expect(trackUserAction).toHaveBeenCalledWith("ApplicantOpenedHelpModal", {
      source: "nav",
      variant: "income",
    })
  })

  it("tracks the ce variant and does not touch the turbo frame", () => {
    const incomeFrame = document.querySelector("#help_modal_content")
    const ceFrame = document.querySelector("#ce_help_modal_content")
    incomeFrame.src = "/should-not-change"
    ceFrame.src = "/left-on-a-topic"

    document.querySelector('a[href="#ce-help-modal"]').click()

    expect(trackUserAction).toHaveBeenCalledWith("ApplicantOpenedHelpModal", {
      source: "nav",
      variant: "ce",
    })
    expect(incomeFrame.src).toBe("/should-not-change")
    expect(ceFrame.src).toBe("/left-on-a-topic")
  })

  it("ignores clicks on unrelated links", () => {
    document.body.insertAdjacentHTML("beforeend", "<a href=\"/elsewhere\">Elsewhere</a>")
    document.querySelector('a[href="/elsewhere"]').click()

    expect(trackUserAction).not.toHaveBeenCalled()
  })
})
