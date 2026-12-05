import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["providerSelect", "modelSelect", "apiKeyField"]

  connect() {
    this.filterModels()
    this.toggleApiKeyFields()
  }

  providerChanged() {
    this.filterModels()
    this.toggleApiKeyFields()
  }

  modelChanged() {
    this.toggleApiKeyFields()
  }

  filterModels() {
    const provider = this.providerSelectTarget.value

    this.modelSelectTarget.querySelectorAll("optgroup").forEach((group) => {
      group.hidden = group.dataset.provider !== provider
    })

    const selected = this.modelSelectTarget.selectedOptions[0]
    const belongsToProvider = selected?.dataset.provider === provider
    if (belongsToProvider) return

    const first = this.modelSelectTarget.querySelector(`optgroup[data-provider="${provider}"] option`)
    if (first) first.selected = true
  }

  toggleApiKeyFields() {
    const modelOption = this.modelSelectTarget.selectedOptions[0]
    const provider = modelOption?.dataset.provider || this.providerSelectTarget.value

    this.apiKeyFieldTargets.forEach((field) => {
      field.style.display = field.dataset.provider === provider ? "" : "none"
    })
  }
}
