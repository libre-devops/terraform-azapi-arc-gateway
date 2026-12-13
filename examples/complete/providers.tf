provider "azurerm" {
  features {}

  # azurerm 5 registers no resource providers by default. The gateway needs Microsoft.HybridCompute
  # registered; in a subscription that already has Arc-enabled servers this changes nothing.
  resource_providers_to_register = ["Microsoft.HybridCompute"]

  storage_use_azuread = true
  use_oidc            = true
}

# azapi creates the gateway: azurerm has no resource for it. It authenticates like azurerm (OIDC in
# CI, the Azure CLI locally).
provider "azapi" {
  use_oidc = true
}
