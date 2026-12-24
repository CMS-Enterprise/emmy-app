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
    "curlButton",
    "error",
    "linkCard",
    "linkInput",
    "linkOpen",
    "linkCopied",
    "curlCard",
    "curlInput",
    "curlCopied",
  ]
  static values = {
    invitationTypes: Object,
    inUseMessage: String,
    notInUseMessage: String,
    errorMessage: String,
  }

  connect() {
    this.selectAgency()
  }

  selectAgency() {
    const inUse = this.invitationTypesValue[this.agencyTarget.value]
    this.invitationOptionTargets.forEach((option) => {
      const input = option.querySelector("input")
      const isInUse = inUse.includes(input.value)
      option.classList.toggle("launcher__invitation--unused", !isInUse)
      option.querySelector("[data-invitation-usage]").textContent = isInUse
        ? this.inUseMessageValue
        : this.notInUseMessageValue
    })
    this.selectInvitationType()
  }

  selectInvitationType() {
    const selected = this.invitationTypeTargets.find((input) => input.checked)
    const generic = selected.dataset.generic === "true"
    const activity = selected.dataset.activity === "true"
    this.personaFieldsTarget.hidden = this.personaFieldsTarget.disabled = generic
    this.genericNoteTarget.hidden = !generic
    this.overrideFieldsTarget.hidden = this.overrideFieldsTarget.disabled = generic
    this.curlButtonTarget.hidden = generic
    this.activityOverridesTarget.hidden = !activity
    this.activityOverridesTarget.querySelectorAll("input").forEach((input) => {
      input.disabled = !activity
    })
    this.invalidateOutput()
  }

  async launch(event) {
    event.preventDefault()
    this.invalidateOutput()
    this.submitTargets.forEach((button) => {
      button.disabled = true
    })
    const revision = this.revision
    const fields = new FormData(this.formTarget)
    const output = event.submitter?.value === "curl" ? "curl" : "url"
    const payload = { overrides: {}, output }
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
      if (!result[output])
        throw new Error(
          result.error ||
            result.errors?.map((error) => error.message).join("; ") ||
            this.errorMessageValue
        )
      if (output === "curl") {
        this.curlInputTarget.value = result.curl
        this.curlCardTarget.hidden = false
        this.curlInputTarget.focus()
      } else {
        this.linkInputTarget.value = result.url
        this.linkOpenTarget.href = result.url
        this.linkCardTarget.hidden = false
        this.linkInputTarget.focus()
      }
    } catch (error) {
      if (revision !== this.revision) return
      this.errorTarget.textContent = error.message || this.errorMessageValue
      this.errorTarget.hidden = false
    } finally {
      this.submitTargets.forEach((button) => {
        button.disabled = false
      })
    }
  }

  copyLink() {
    return this.copy(this.linkInputTarget, this.linkCopiedTarget)
  }

  copyCurl() {
    return this.copy(this.curlInputTarget, this.curlCopiedTarget)
  }

  async copy(input, copied) {
    const revision = this.revision
    try {
      await navigator.clipboard.writeText(input.value)
      if (revision === this.revision) copied.hidden = false
    } catch (_) {
      input.focus()
      input.select()
    }
  }

  invalidateOutput() {
    this.revision = (this.revision || 0) + 1
    this.linkCardTarget.hidden = true
    this.linkInputTarget.value = ""
    this.linkOpenTarget.removeAttribute("href")
    this.linkCopiedTarget.hidden = true
    this.curlCardTarget.hidden = true
    this.curlInputTarget.value = ""
    this.curlCopiedTarget.hidden = true
    this.errorTarget.hidden = true
  }
}
