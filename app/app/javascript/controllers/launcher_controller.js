import { Controller } from "@hotwired/stimulus"
import { fetchInternal } from "../utilities/fetchInternal"

export default class extends Controller {
  static targets = [
    "form",
    "agency",
    "invitationType",
    "invitationOption",
    "personaFields",
    "genericNote",
    "overrideFields",
    "activityOverrides",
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
    const available = this.invitationTypesValue[this.agencyTarget.value]
    this.invitationOptionTargets.forEach((option) => {
      const input = option.querySelector("input")
      option.hidden = input.disabled = !available.includes(input.value)
      if (input.disabled) input.checked = false
    })
    if (!this.invitationTypeTargets.some((input) => input.checked)) {
      this.invitationTypeTargets.find((input) => input.value === available[0]).checked = true
    }
    this.selectInvitationType()
  }

  selectInvitationType() {
    const selected = this.invitationTypeTargets.find((input) => input.checked)
    const generic = selected.dataset.generic === "true"
    const activity = selected.dataset.activity === "true"
    this.personaFieldsTarget.hidden = this.personaFieldsTarget.disabled = generic
    this.genericNoteTarget.hidden = !generic
    this.overrideFieldsTarget.hidden = this.overrideFieldsTarget.disabled = generic
    this.activityOverridesTarget.hidden = !activity
    this.activityOverridesTarget.querySelectorAll("input").forEach((input) => {
      input.disabled = !activity
    })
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
