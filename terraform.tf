terraform {
  required_version = ">= 1.9.0, < 2.0.0"

  required_providers {
    azapi = {
      source = "Azure/azapi"
      # 2.9.0 added list_unique_id_property and ignore_other_items_in_list (plan extensions are
      # managed as a partial list), and made an azapi_resource_action's api-version changeable
      # without recreating it, so bumping an api-version never fires a destroy-time reset.
      version = ">= 2.9.0, < 3.0.0"
    }
  }
}
