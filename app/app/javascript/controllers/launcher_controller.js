import { Controller } from "@hotwired/stimulus"
import { fetchInternal } from "../utilities/fetchInternal"

export default class extends Controller {
  static targets = [
    "form",
    "agency",
    "invitationType",
    "invitationOption",
    "unusedInvitationNotice",
    "unusedInvitationMessage",
    "personaFields",
    "persona",
    "indexingField",
    "genericNote",
    "overrideFields",
    "activityOverrides",
    "reportingWindow",
    "customReportingFields",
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
    "apiKeyHint",
    "apiKeyHintContent",
  ]
  static values = {
    invitationTypes: Object,
    unusedInvitationMessage: String,
    personas: Object,
    metadataDefaults: Object,
    metadataFields: Object,
    errorMessage: String,
  }

  connect() {
    this.selectAgency()
  }

  selectAgency() {
    this.updateApiKeyHint()
    const inUse = this.invitationTypesValue[this.agencyTarget.value]
    this.invitationOptionTargets.forEach((option) => {
      const input = option.querySelector("input")
      option.classList.toggle("launcher__invitation--unused", !inUse.includes(input.value))
    })
    this.invitationTypeTargets.find((input) => inUse.includes(input.value)).checked = true
    this.selectInvitationType()
  }

  updateApiKeyHint() {
    const tooltip = document.getElementById(this.apiKeyHintTarget.getAttribute("aria-describedby"))
    if (!tooltip) return

    const content = this.apiKeyHintContentTarget.content.cloneNode(true)
    const command = content.querySelector("code")
    command.textContent = command.textContent.replace("__AGENCY__", this.agencyTarget.value)
    tooltip.replaceChildren(content)
  }

  selectInvitationType() {
    const selected = this.invitationTypeTargets.find((input) => input.checked)
    const inUse = this.invitationTypesValue[this.agencyTarget.value].includes(selected.value)
    this.unusedInvitationNoticeTarget.hidden = inUse
    this.unusedInvitationMessageTarget.textContent = inUse
      ? ""
      : this.unusedInvitationMessageValue.replace(
          "__AGENCY__",
          this.agencyTarget.selectedOptions[0].text
        )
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
    this.selectReportingWindow()
    this.resetIndexingFields()
  }

  selectReportingWindow() {
    const custom =
      !this.activityOverridesTarget.hidden &&
      this.reportingWindowTargets.some((input) => input.checked && input.value === "custom")
    this.customReportingFieldsTarget.hidden = !custom
    this.customReportingFieldsTarget.disabled = !custom
  }

  resetIndexingFields() {
    const invitationType = this.invitationTypeTargets.find((input) => input.checked).value
    const persona = this.personaTargets.find((input) => input.checked).value
    const fields = this.metadataFieldsValue[this.agencyTarget.value][invitationType]
    const values = { ...this.metadataDefaultsValue, ...this.personasValue[persona] }
    this.indexingFieldTargets.forEach((field) => {
      const input = field.querySelector("input")
      const name = field.dataset.indexingField
      field.hidden = input.disabled = !fields.includes(name)
      input.value = values[name] ?? ""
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
    const payload = { overrides: {}, indexing: {}, output }
    fields.forEach((value, key) => {
      const nested = key.match(/^(overrides|indexing)\[(.+)\]$/)
      if (nested) payload[nested[1]][nested[2]] = value
      else payload[key] = value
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
