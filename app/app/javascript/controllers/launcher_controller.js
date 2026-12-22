import { Controller } from "@hotwired/stimulus"
import { fetchInternal } from "../utilities/fetchInternal"

export default class extends Controller {
  static targets = [
    "form",
    "agency",
    "invitationType",
    "personaFields",
    "genericNote",
    "overrideFields",
    "activityOverrides",
    "reportingWindow",
    "renewalOverride",
    "submit",
    "error",
    "linkCard",
    "linkInput",
    "linkOpen",
    "linkCopied",
  ]
  static values = { invitationTypes: Object, errorMessage: String }

  connect() {
    this.selectAgency()
  }

  selectAgency() {
    const previous = this.invitationTypeTarget.value
    this.invitationTypeTarget.replaceChildren(
      ...this.invitationTypesValue[this.agencyTarget.value].map(
        (type) => new Option(type.label, type.id)
      )
    )
    if (this.invitationTypesValue[this.agencyTarget.value].some((type) => type.id === previous)) {
      this.invitationTypeTarget.value = previous
    }
    this.selectInvitationType()
  }

  selectInvitationType() {
    const type = this.invitationTypesValue[this.agencyTarget.value].find(
      (preset) => preset.id === this.invitationTypeTarget.value
    )
    this.personaFieldsTarget.hidden = this.personaFieldsTarget.disabled = type.generic
    this.genericNoteTarget.hidden = !type.generic
    this.overrideFieldsTarget.hidden = this.overrideFieldsTarget.disabled = type.generic
    this.activityOverridesTarget.hidden = !type.activity
    this.activityOverridesTarget.querySelectorAll("input, select").forEach((input) => {
      input.disabled = !type.activity
    })
    this.selectWindow()
  }

  selectWindow() {
    const renewal =
      !this.activityOverridesTarget.hidden && this.reportingWindowTarget.value === "renewal"
    this.renewalOverrideTarget.hidden = !renewal
    this.renewalOverrideTarget.querySelector("input").disabled = !renewal
    this.invalidateLink()
  }

  async launch(event) {
    event.preventDefault()
    this.invalidateLink()
    this.submitTarget.disabled = true
    const revision = this.revision
    const fields = new FormData(this.formTarget)
    const payload = { overrides: {} }
    fields.forEach((value, key) => {
      const override = key.match(/^overrides\[(.+)\]$/)
      if (override && value) payload.overrides[override[1]] = value
      else if (!override) payload[key] = value
    })
    try {
      const result = await fetchInternal(this.formTarget.action, {
        method: "POST",
        headers: { Accept: "application/json" },
        body: JSON.stringify(payload),
      })
      if (revision !== this.revision) return
      if (!result.url)
        throw new Error(
          result.error ||
            result.errors?.map((error) => error.message).join("; ") ||
            this.errorMessageValue
        )
      this.linkInputTarget.value = result.url
      this.linkOpenTarget.href = result.url
      this.linkCardTarget.hidden = false
      this.linkInputTarget.focus()
    } catch (error) {
      if (revision !== this.revision) return
      this.errorTarget.textContent = error.message || this.errorMessageValue
      this.errorTarget.hidden = false
    } finally {
      this.submitTarget.disabled = false
    }
  }

  async copy() {
    try {
      await navigator.clipboard.writeText(this.linkInputTarget.value)
      this.linkCopiedTarget.hidden = false
    } catch (_) {
      this.linkInputTarget.focus()
      this.linkInputTarget.select()
    }
  }

  invalidateLink() {
    this.revision = (this.revision || 0) + 1
    this.linkCardTarget.hidden = true
    this.linkInputTarget.value = ""
    this.linkOpenTarget.removeAttribute("href")
    this.linkCopiedTarget.hidden = true
    this.errorTarget.hidden = true
  }
}
