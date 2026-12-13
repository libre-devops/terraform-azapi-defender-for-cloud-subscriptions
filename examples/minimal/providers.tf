provider "azurerm" {
  features {}

  # azurerm 5 registers no resource providers by default; this example needs none registered.
  resource_providers_to_register = []

  storage_use_azuread = true
  use_oidc            = true
}

# azapi writes the Defender for Cloud configuration. Each resource names its subscription in
# parent_id, so this one provider reaches every subscription the identity can manage.
provider "azapi" {
  use_oidc = true
}
