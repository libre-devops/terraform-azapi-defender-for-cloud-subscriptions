<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

One baseline across the subscription the providers sign in to and any in
`additional_subscription_ids`: Defender CSPM, Defender for Servers Plan 2 (Plan 1 in the
subscriptions listed in `servers_plan_1_subscription_ids`), Defender for Storage with malware
scanning capped at 5,000 GB a month per account, Key Vault and Resource Manager, the security
contact, the Defender for Endpoint and Defender for Cloud Apps integrations, a custom workspace
(created here with the libre-devops resource group and workspace modules) and the vulnerability
assessment provider.

**This turns on paid Defender plans in every subscription listed.** Read the module README's Cost
section first. `just e2e complete` applies then always destroys, which puts every plan back to Free,
and needs `DEFENDER_ACCEPT_BILLING=yes`.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
# Complete call: one baseline across the current subscription and any others listed, with Plan 1
# for Defender for Servers where a subscription asks for it, the security contact, the integration
# settings, a custom workspace and the vulnerability assessment provider.
#
# This turns on paid Defender plans in every subscription listed. See the module README's Cost
# section before applying it.
data "azurerm_subscription" "current" {}

locals {
  location = lookup(var.regions, var.loc, "uksouth")
  rg_name  = "rg-${var.short}-${var.loc}-${terraform.workspace}-mdc-001"
  law_name = "log-${var.short}-${var.loc}-${terraform.workspace}-mdc-001"

  subscription_ids = concat([data.azurerm_subscription.current.id], var.additional_subscription_ids)
}

module "tags" {
  source  = "libre-devops/tags/azurerm"
  version = "~> 4.0"

  cost_centre     = "1888/67"
  owner           = "soc@example.com"
  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo
}

module "rg" {
  source  = "libre-devops/rg/azurerm"
  version = "~> 5.0"

  resource_groups = [{ name = local.rg_name, location = local.location, tags = module.tags.tags }]
}

module "law" {
  source  = "libre-devops/log-analytics-workspace/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  log_analytics_workspaces = {
    (local.law_name) = { retention_in_days = 30 }
  }
}

module "defender_for_cloud_subscriptions" {
  source = "../../"

  subscription_ids = local.subscription_ids

  plans = {
    CloudPosture = { tier = "Standard" }
    VirtualMachines = {
      tier     = "Standard"
      sub_plan = "P2"
      extensions = {
        AgentlessVmScanning = { enabled = true, additional_properties = { ExclusionTags = "[]" } }
      }
    }
    StorageAccounts = {
      tier     = "Standard"
      sub_plan = "DefenderForStorageV2"
      extensions = {
        OnUploadMalwareScanning = { enabled = true, additional_properties = { CapGBPerMonthPerStorageAccount = "5000" } }
        SensitiveDataDiscovery  = { enabled = true }
      }
    }
    KeyVaults = { tier = "Standard" }
    Arm       = { tier = "Standard" }
  }

  # Subscriptions that take Defender for Servers Plan 1 instead of Plan 2.
  subscription_overrides = {
    for id in var.servers_plan_1_subscription_ids : id => {
      plans = { VirtualMachines = { tier = "Standard", sub_plan = "P1" } }
    }
  }

  security_contact = {
    emails                         = var.security_contact_emails
    notification_roles             = ["Owner"]
    alert_minimal_severity         = "Medium"
    attack_path_minimal_risk_level = "High"
  }

  settings = {
    WDATP = true
    MCAS  = true
  }

  workspace_id                             = module.law.workspace_ids[local.law_name]
  server_vulnerability_assessment_provider = "MdeTvm"
}
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_azapi"></a> [azapi](#requirement\_azapi) | >= 2.9.0, < 3.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 5.0.0, < 6.0.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_defender_for_cloud_subscriptions"></a> [defender\_for\_cloud\_subscriptions](#module\_defender\_for\_cloud\_subscriptions) | ../../ | n/a |
| <a name="module_law"></a> [law](#module\_law) | libre-devops/log-analytics-workspace/azurerm | ~> 5.0 |
| <a name="module_rg"></a> [rg](#module\_rg) | libre-devops/rg/azurerm | ~> 5.0 |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/azurerm | ~> 4.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_subscription.current](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/data-sources/subscription) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_additional_subscription_ids"></a> [additional\_subscription\_ids](#input\_additional\_subscription\_ids) | Further subscriptions the baseline applies to, as /subscriptions/<guid> ids, alongside the one the providers sign in to. | `list(string)` | `[]` | no |
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | The branch the deployment ran from, for the tags module. | `string` | `"main"` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | The repository the deployment ran from, for the tags module. | `string` | `"libre-devops/terraform-azapi-defender-for-cloud-subscriptions"` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short Azure region code used in resource names (for example uks). | `string` | `"uks"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to Azure region slugs. | `map(string)` | <pre>{<br/>  "eus": "eastus",<br/>  "euw": "westeurope",<br/>  "uks": "uksouth",<br/>  "ukw": "ukwest"<br/>}</pre> | no |
| <a name="input_security_contact_emails"></a> [security\_contact\_emails](#input\_security\_contact\_emails) | Addresses Defender for Cloud emails about alerts and attack paths. The default is a documentation address (RFC 2606): replace it. | `list(string)` | <pre>[<br/>  "soc@example.com"<br/>]</pre> | no |
| <a name="input_servers_plan_1_subscription_ids"></a> [servers\_plan\_1\_subscription\_ids](#input\_servers\_plan\_1\_subscription\_ids) | Subscriptions, from those the baseline applies to, that take Defender for Servers Plan 1 instead of Plan 2. | `list(string)` | `[]` | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_plans"></a> [plans](#output\_plans) | Every subscription plan the module manages, with what ARM last reported. |
| <a name="output_security_contact_ids"></a> [security\_contact\_ids](#output\_security\_contact\_ids) | Map of subscription guid to the id of its default security contact. |
| <a name="output_standard_plans"></a> [standard\_plans](#output\_standard\_plans) | Map of subscription guid to the plans set to Standard there: the billable set. |
| <a name="output_workspace_setting_ids"></a> [workspace\_setting\_ids](#output\_workspace\_setting\_ids) | Map of subscription guid to the id of its workspace setting. |
<!-- END_TF_DOCS -->
