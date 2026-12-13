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
