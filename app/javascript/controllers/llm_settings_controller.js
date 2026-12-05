import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["providerSelect", "modelSelect", "apiKeyField", "showAllToggle"]

  connect() {
    this.filterModels()
    this.toggleApiKeyFields()
  }

  providerChanged() {
    this.filterModels()
    this.toggleApiKeyFields()
  }

  modelChanged() {
    this.filterModels()
    this.toggleApiKeyFields()
  }

  toggleShowAll() {
    this.filterModels()
  }

  // Show the selected provider's models. Unless "show all models" is checked,
  // non-recommended models are hidden — but never hide every model for a
  // provider (otherwise the select would render blank), and always keep the
  // current selection visible.
  filterModels() {
    const provider = this.providerSelectTarget.value
    const showAll = this.hasShowAllToggleTarget && this.showAllToggleTarget.checked

    this.modelSelectTarget.querySelectorAll("optgroup").forEach((group) => {
      const isSelectedProvider = group.dataset.provider === provider
      group.hidden = !isSelectedProvider
      if (!isSelectedProvider) return

      const options = Array.from(group.querySelectorAll("option"))
      const hasRecommended = options.some((option) => option.dataset.recommended === "true")

      options.forEach((option) => {
        const recommended = option.dataset.recommended === "true"
        option.hidden = !showAll && hasRecommended && !recommended && !option.selected
      })
    })

    this.selectFirstVisibleModel(provider)
  }

  selectFirstVisibleModel(provider) {
    const selected = this.modelSelectTarget.selectedOptions[0]
    if (selected && !selected.hidden && selected.dataset.provider === provider) return

    const first = this.modelSelectTarget.querySelector(`optgroup[data-provider="${provider}"] option:not([hidden])`)
    if (first) first.selected = true
  }

  toggleApiKeyFields() {
    const provider = this.providerSelectTarget.value

    this.apiKeyFieldTargets.forEach((field) => {
      field.style.display = field.dataset.provider === provider ? "" : "none"
    })
  }
}
