# Plan-time tests. azapi is mocked, so no credentials and no calls to Azure:
#   terraform init -backend=false && terraform test
#
# override_during = plan makes the mocked values available at plan, so the check blocks see known
# values (needs Terraform 1.11 or later). azapi still validates the type and body of every
# azapi_resource against its embedded schema, so these runs also prove the default api-versions are
# ones the installed azapi knows.

mock_provider "azapi" {
  override_during = plan

  mock_resource "azapi_update_resource" {
    defaults = {
      id     = "/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.Security/pricings/VirtualMachines"
      output = { pricing_tier = "Standard" }
    }
  }

  mock_resource "azapi_resource" {
    defaults = {
      id     = "/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.Security/securityContacts/default"
      output = {}
    }
  }

  mock_resource "azapi_resource_action" {
    defaults = {
      id     = "/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.Security/pricings/VirtualMachines"
      output = {}
    }
  }
}

variables {
  subscription_ids = [
    "/subscriptions/00000000-0000-0000-0000-000000000001",
    "00000000-0000-0000-0000-000000000002",
    "/subscriptions/00000000-0000-0000-0000-0000000000AB",
  ]
}

# -- Defaults ---------------------------------------------------------------------------------------

run "nothing_is_managed_by_default" {
  command = plan

  assert {
    condition     = length(azapi_update_resource.plan) == 0 && length(azapi_update_resource.setting) == 0
    error_message = "With no plans or settings, no plan or setting should be managed."
  }

  assert {
    condition     = length(azapi_resource.security_contact) == 0 && length(azapi_resource.workspace_setting) == 0 && length(azapi_resource.server_vulnerability_assessment) == 0
    error_message = "With nothing set, no contact, workspace or vulnerability assessment setting should be managed."
  }

  assert {
    condition     = output.subscription_ids == ["/subscriptions/00000000-0000-0000-0000-000000000001", "/subscriptions/00000000-0000-0000-0000-000000000002", "/subscriptions/00000000-0000-0000-0000-0000000000ab"]
    error_message = "Subscription ids should be normalised to /subscriptions/<lower case guid>, whichever form they came in."
  }
}

run "an_empty_subscription_list_manages_nothing" {
  command = plan

  variables {
    subscription_ids                         = []
    plans                                    = { CloudPosture = { tier = "Standard" } }
    settings                                 = { WDATP = true }
    security_contact                         = { emails = ["soc@example.com"] }
    server_vulnerability_assessment_provider = "MdeTvm"
  }

  assert {
    condition     = length(azapi_update_resource.plan) == 0 && length(azapi_update_resource.setting) == 0 && length(azapi_resource.security_contact) == 0 && length(azapi_resource.server_vulnerability_assessment) == 0
    error_message = "With no subscriptions, the baseline should apply to nothing."
  }
}

# -- Plans across subscriptions ---------------------------------------------------------------------

run "plans_apply_to_every_subscription" {
  command = plan

  variables {
    plans = {
      VirtualMachines = {
        tier     = "Standard"
        sub_plan = "P2"
        enforce  = true
        extensions = {
          AgentlessVmScanning       = { enabled = true, additional_properties = { ExclusionTags = "[]" } }
          MdeDesignatedSubscription = { enabled = false }
        }
      }
      CloudPosture = { tier = "Standard" }
      KeyVaults    = { tier = "Free" }
    }
  }

  assert {
    condition     = length(azapi_update_resource.plan) == 9 && length(azapi_resource_action.plan_reset) == 9
    error_message = "Three plans across three subscriptions should be nine plans, each with its reset action."
  }

  assert {
    condition     = azapi_update_resource.plan["00000000-0000-0000-0000-0000000000ab/VirtualMachines"].parent_id == "/subscriptions/00000000-0000-0000-0000-0000000000ab"
    error_message = "Each plan's parent should be its subscription, with the GUID in lower case."
  }

  assert {
    condition     = azapi_update_resource.plan["00000000-0000-0000-0000-000000000001/VirtualMachines"].type == "Microsoft.Security/pricings@2026-07-01"
    error_message = "Plans should use Microsoft.Security/pricings at the default api-version."
  }

  assert {
    condition = jsonencode(azapi_update_resource.plan["00000000-0000-0000-0000-000000000002/VirtualMachines"].body) == jsonencode({
      properties = {
        pricingTier = "Standard"
        subPlan     = "P2"
        enforce     = "True"
        extensions = [
          { name = "AgentlessVmScanning", isEnabled = "True", additionalExtensionProperties = { ExclusionTags = "[]" } },
          { name = "MdeDesignatedSubscription", isEnabled = "False" },
        ]
      }
    })
    error_message = "The VirtualMachines body should carry the tier, sub-plan, enforce and extensions in the API's own form."
  }

  assert {
    condition     = azapi_update_resource.plan["00000000-0000-0000-0000-000000000001/CloudPosture"].body == { properties = { pricingTier = "Standard" } }
    error_message = "A plan with no sub_plan, enforce or extensions should send only the tier, so the service keeps its own values."
  }

  assert {
    condition     = azapi_update_resource.plan["00000000-0000-0000-0000-000000000001/VirtualMachines"].ignore_other_items_in_list == tolist(["properties.extensions"])
    error_message = "Extensions the configuration does not list should be left alone."
  }

  assert {
    condition     = azapi_resource_action.plan_reset["00000000-0000-0000-0000-000000000001/CloudPosture"].method == "PUT" && azapi_resource_action.plan_reset["00000000-0000-0000-0000-000000000001/CloudPosture"].body == { properties = { pricingTier = "Free" } } && azapi_resource_action.plan_reset["00000000-0000-0000-0000-000000000001/CloudPosture"].when == "destroy"
    error_message = "By default the reset action should put the plan back to Free on destroy."
  }

  assert {
    condition     = azapi_resource_action.plan_reset["00000000-0000-0000-0000-000000000002/KeyVaults"].resource_id == "/subscriptions/00000000-0000-0000-0000-000000000002/providers/Microsoft.Security/pricings/KeyVaults"
    error_message = "The reset action should target the plan's own pricing id."
  }

  assert {
    condition     = output.standard_plans["00000000-0000-0000-0000-000000000002"] == tolist(["CloudPosture", "VirtualMachines"])
    error_message = "standard_plans should list the billable plans per subscription, sorted, without the Free ones."
  }
}

run "overrides_replace_add_and_exclude_plans" {
  command = plan

  variables {
    plans = {
      VirtualMachines = { tier = "Standard", sub_plan = "P2" }
      KeyVaults       = { tier = "Standard" }
    }
    subscription_overrides = {
      "00000000-0000-0000-0000-000000000002" = {
        plans = {
          VirtualMachines = { tier = "Standard", sub_plan = "P1" }
          StorageAccounts = { tier = "Standard", sub_plan = "DefenderForStorageV2", extensions = { OnUploadMalwareScanning = { enabled = true, additional_properties = { CapGBPerMonthPerStorageAccount = "5000" } } } }
        }
      }
      "/subscriptions/00000000-0000-0000-0000-0000000000AB" = {
        excluded_plans = ["KeyVaults"]
      }
    }
  }

  assert {
    condition     = azapi_update_resource.plan["00000000-0000-0000-0000-000000000002/VirtualMachines"].body.properties.subPlan == "P1" && azapi_update_resource.plan["00000000-0000-0000-0000-000000000001/VirtualMachines"].body.properties.subPlan == "P2"
    error_message = "An override entry should replace the baseline entry for its subscription only."
  }

  assert {
    condition     = contains(keys(azapi_update_resource.plan), "00000000-0000-0000-0000-000000000002/StorageAccounts") && !contains(keys(azapi_update_resource.plan), "00000000-0000-0000-0000-000000000001/StorageAccounts")
    error_message = "An override can add a plan the baseline does not have, for its subscription only."
  }

  assert {
    condition     = !contains(keys(azapi_update_resource.plan), "00000000-0000-0000-0000-0000000000ab/KeyVaults") && contains(keys(azapi_update_resource.plan), "00000000-0000-0000-0000-0000000000ab/VirtualMachines")
    error_message = "An excluded plan should not be managed in that subscription, and the override key should match in any case and form."
  }

  assert {
    condition     = length(azapi_update_resource.plan) == 6
    error_message = "Two baseline plans in three subscriptions, plus one added and one excluded, should be six plans."
  }

  assert {
    condition     = jsonencode(azapi_update_resource.plan["00000000-0000-0000-0000-000000000002/StorageAccounts"].body.properties.extensions[0].additionalExtensionProperties) == jsonencode({ CapGBPerMonthPerStorageAccount = "5000" })
    error_message = "Extension properties should be passed through as given."
  }
}

run "reset_off_only_reads_on_destroy" {
  command = plan

  variables {
    plans            = { CloudPosture = { tier = "Standard" } }
    settings         = { WDATP = true }
    reset_on_destroy = { plans = false, settings = false }
  }

  assert {
    condition     = alltrue([for a in values(azapi_resource_action.plan_reset) : a.method == "GET" && a.body == null])
    error_message = "With reset_on_destroy.plans = false the destroy-time action should only read the plan."
  }

  assert {
    condition     = alltrue([for a in values(azapi_resource_action.setting_reset) : a.method == "GET" && a.body == null])
    error_message = "With reset_on_destroy.settings = false the destroy-time action should only read the setting."
  }
}

# -- Settings ---------------------------------------------------------------------------------------

run "settings_use_the_right_kind_and_merge_overrides" {
  command = plan

  variables {
    settings = { WDATP = true, MCAS = true, Sentinel = false }
    subscription_overrides = {
      "00000000-0000-0000-0000-000000000001" = { settings = { MCAS = false, WDATP_UNIFIED_SOLUTION = true } }
    }
  }

  assert {
    condition     = azapi_update_resource.setting["00000000-0000-0000-0000-000000000002/WDATP"].body == { kind = "DataExportSettings", properties = { enabled = true } }
    error_message = "Defender for Endpoint integration should be a DataExportSettings setting."
  }

  assert {
    condition     = azapi_update_resource.setting["00000000-0000-0000-0000-000000000002/Sentinel"].body == { kind = "AlertSyncSettings", properties = { enabled = false } }
    error_message = "Sentinel should be an AlertSyncSettings setting."
  }

  assert {
    condition     = azapi_update_resource.setting["00000000-0000-0000-0000-000000000001/MCAS"].body.properties.enabled == false && azapi_update_resource.setting["00000000-0000-0000-0000-000000000002/MCAS"].body.properties.enabled == true
    error_message = "An override setting should change that subscription only."
  }

  assert {
    condition     = length(azapi_update_resource.setting) == 10
    error_message = "Three settings in three subscriptions plus one added by override should be ten settings."
  }

  assert {
    condition     = azapi_resource_action.setting_reset["00000000-0000-0000-0000-000000000002/Sentinel"].body == { kind = "AlertSyncSettings", properties = { enabled = false } } && azapi_resource_action.setting_reset["00000000-0000-0000-0000-000000000002/Sentinel"].method == "PUT"
    error_message = "By default the setting reset should put the setting back to enabled = false, with its own kind."
  }
}

# -- Security contacts ------------------------------------------------------------------------------

run "security_contact_defaults_match_microsoft" {
  command = plan

  variables {
    security_contact = { emails = ["soc@example.com", "secops@example.com"], phone = "+44 20 7946 0000" }
  }

  assert {
    condition     = length(azapi_resource.security_contact) == 3
    error_message = "The baseline contact should be set in every subscription."
  }

  assert {
    condition = jsonencode(azapi_resource.security_contact["00000000-0000-0000-0000-000000000001"].body) == jsonencode({
      properties = {
        emails              = "soc@example.com;secops@example.com"
        isEnabled           = true
        phone               = "+44 20 7946 0000"
        notificationsByRole = { state = "On", roles = ["Owner"] }
        notificationsSources = [
          { sourceType = "Alert", minimalSeverity = "High" },
          { sourceType = "AttackPath", minimalRiskLevel = "High" },
        ]
      }
    })
    error_message = "The contact body should join the addresses with semicolons and default to owners, high severity alerts and high risk attack paths."
  }

  assert {
    condition     = azapi_resource.security_contact["00000000-0000-0000-0000-000000000001"].name == "default" && azapi_resource.security_contact["00000000-0000-0000-0000-000000000001"].type == "Microsoft.Security/securityContacts@2023-12-01-preview"
    error_message = "The contact should be the default contact at the default api-version."
  }
}

run "security_contact_sources_roles_and_overrides" {
  command = plan

  variables {
    security_contact = {
      emails                         = ["soc@example.com"]
      notification_roles             = []
      alert_minimal_severity         = "Off"
      attack_path_minimal_risk_level = "Critical"
    }
    subscription_overrides = {
      "00000000-0000-0000-0000-000000000002" = {
        security_contact = { emails = ["team-b@example.com"], notification_roles = ["Owner", "Contributor"], alert_minimal_severity = "Medium" }
      }
    }
  }

  assert {
    condition     = jsonencode(azapi_resource.security_contact["00000000-0000-0000-0000-000000000001"].body.properties.notificationsByRole) == jsonencode({ state = "Off", roles = [] })
    error_message = "An empty notification_roles list should turn role notifications off."
  }

  assert {
    condition     = jsonencode(azapi_resource.security_contact["00000000-0000-0000-0000-000000000001"].body.properties.notificationsSources) == jsonencode([{ sourceType = "AttackPath", minimalRiskLevel = "Critical" }])
    error_message = "alert_minimal_severity = \"Off\" should leave the alert source out."
  }

  assert {
    condition     = azapi_resource.security_contact["00000000-0000-0000-0000-000000000002"].body.properties.emails == "team-b@example.com" && jsonencode(azapi_resource.security_contact["00000000-0000-0000-0000-000000000002"].body.properties.notificationsByRole.roles) == jsonencode(["Owner", "Contributor"])
    error_message = "An override contact should replace the baseline contact for its subscription."
  }
}

run "override_contact_without_baseline" {
  command = plan

  variables {
    subscription_overrides = {
      "00000000-0000-0000-0000-000000000002" = { security_contact = { emails = ["team-b@example.com"] } }
    }
  }

  assert {
    condition     = keys(azapi_resource.security_contact) == ["00000000-0000-0000-0000-000000000002"]
    error_message = "With no baseline contact, only the subscription with an override contact should get one."
  }
}

# -- Workspace and vulnerability assessment ---------------------------------------------------------

run "workspace_and_vulnerability_assessment_settings" {
  command = plan

  variables {
    workspace_id                             = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.OperationalInsights/workspaces/log-ldo-uks-tst-01"
    server_vulnerability_assessment_provider = "MdeTvm"
    subscription_overrides = {
      "00000000-0000-0000-0000-000000000002" = { workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/rg-ldo-uks-tst-02/providers/Microsoft.OperationalInsights/workspaces/log-ldo-uks-tst-02" }
    }
  }

  assert {
    condition = azapi_resource.workspace_setting["00000000-0000-0000-0000-0000000000ab"].body == {
      properties = {
        workspaceId = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.OperationalInsights/workspaces/log-ldo-uks-tst-01"
        scope       = "/subscriptions/00000000-0000-0000-0000-0000000000ab"
      }
    }
    error_message = "The workspace setting should point the subscription, as its scope, at the workspace."
  }

  assert {
    condition     = endswith(azapi_resource.workspace_setting["00000000-0000-0000-0000-000000000002"].body.properties.workspaceId, "log-ldo-uks-tst-02")
    error_message = "An override workspace should replace the baseline workspace."
  }

  assert {
    condition     = azapi_resource.server_vulnerability_assessment["00000000-0000-0000-0000-000000000001"].body == { kind = "AzureServersSetting", properties = { selectedProvider = "MdeTvm" } } && azapi_resource.server_vulnerability_assessment["00000000-0000-0000-0000-000000000001"].name == "azureServersSetting"
    error_message = "The vulnerability assessment setting should be the azureServersSetting kind with MdeTvm."
  }

  assert {
    condition     = length(azapi_resource.workspace_setting) == 3 && length(azapi_resource.server_vulnerability_assessment) == 3 && azapi_resource.workspace_setting["00000000-0000-0000-0000-000000000001"].type == "Microsoft.Security/workspaceSettings@2017-08-01-preview"
    error_message = "Both settings should be set in every subscription, the workspace setting at 2017-08-01-preview (the version azapi 2.14 knows)."
  }
}

# -- API versions -----------------------------------------------------------------------------------

run "api_versions_are_variables" {
  command = plan

  variables {
    plans                                       = { CloudPosture = { tier = "Standard" } }
    settings                                    = { WDATP = true }
    security_contact                            = { emails = ["soc@example.com"] }
    workspace_id                                = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.OperationalInsights/workspaces/log-ldo-uks-tst-01"
    server_vulnerability_assessment_provider    = "MdeTvm"
    pricing_api_version                         = "2099-01-01"
    setting_api_version                         = "2099-02-01"
    security_contact_api_version                = "2099-03-01-preview"
    workspace_setting_api_version               = "2099-04-01-preview"
    server_vulnerability_assessment_api_version = "2099-05-01"
    # azapi knows none of these versions, so its schema check is switched off for the run.
    schema_validation_enabled = false
  }

  assert {
    condition     = azapi_update_resource.plan["00000000-0000-0000-0000-000000000001/CloudPosture"].type == "Microsoft.Security/pricings@2099-01-01" && azapi_resource_action.plan_reset["00000000-0000-0000-0000-000000000001/CloudPosture"].type == "Microsoft.Security/pricings@2099-01-01"
    error_message = "pricing_api_version should drive the plan and its reset."
  }

  assert {
    condition     = azapi_update_resource.setting["00000000-0000-0000-0000-000000000001/WDATP"].type == "Microsoft.Security/settings@2099-02-01"
    error_message = "setting_api_version should drive the settings."
  }

  assert {
    condition     = azapi_resource.security_contact["00000000-0000-0000-0000-000000000001"].type == "Microsoft.Security/securityContacts@2099-03-01-preview" && azapi_resource.security_contact["00000000-0000-0000-0000-000000000001"].schema_validation_enabled == false
    error_message = "security_contact_api_version and schema_validation_enabled should drive the contact."
  }

  assert {
    condition     = azapi_resource.workspace_setting["00000000-0000-0000-0000-000000000001"].type == "Microsoft.Security/workspaceSettings@2099-04-01-preview" && azapi_resource.server_vulnerability_assessment["00000000-0000-0000-0000-000000000001"].type == "Microsoft.Security/serverVulnerabilityAssessmentsSettings@2099-05-01"
    error_message = "The workspace and vulnerability assessment api-versions should be variables."
  }
}

run "retries_can_be_turned_off" {
  command = plan

  variables {
    plans                     = { CloudPosture = { tier = "Standard" } }
    retry_error_message_regex = null
  }

  assert {
    condition     = azapi_update_resource.plan["00000000-0000-0000-0000-000000000001/CloudPosture"].retry == null
    error_message = "retry_error_message_regex = null should turn retries off."
  }
}

# -- Checks -----------------------------------------------------------------------------------------

run "check_deprecated_plan" {
  command = plan

  variables {
    plans = { KubernetesService = { tier = "Standard" } }
  }

  expect_failures = [check.no_deprecated_plans_turned_on]
}

run "check_undocumented_extension" {
  command = plan

  variables {
    plans = { KeyVaults = { tier = "Standard", extensions = { AgentlessVmScanning = { enabled = true } } } }
  }

  expect_failures = [check.extensions_are_documented_for_their_plan]
}

run "check_plan_2_extension_on_plan_1" {
  command = plan

  variables {
    plans = { VirtualMachines = { tier = "Standard", sub_plan = "P1", extensions = { FileIntegrityMonitoring = { enabled = true } } } }
  }

  expect_failures = [check.plan_2_extensions_on_plan_2]
}

run "check_contact_without_recipients" {
  command = plan

  variables {
    security_contact = { emails = [], notification_roles = [] }
  }

  expect_failures = [check.security_contacts_have_recipients]
}

run "check_contact_without_sources" {
  command = plan

  variables {
    security_contact = { emails = ["soc@example.com"], alert_minimal_severity = "Off", attack_path_minimal_risk_level = "Off" }
  }

  expect_failures = [check.security_contacts_have_sources]
}

# -- Validations ------------------------------------------------------------------------------------

run "rejects_unknown_plan" {
  command = plan
  variables {
    plans = { Servers = { tier = "Standard" } }
  }
  expect_failures = [var.plans]
}

run "rejects_unknown_tier" {
  command = plan
  variables {
    plans = { CloudPosture = { tier = "Premium" } }
  }
  expect_failures = [var.plans]
}

run "rejects_sub_plan_on_free" {
  command = plan
  variables {
    plans = { VirtualMachines = { tier = "Free", sub_plan = "P1" } }
  }
  expect_failures = [var.plans]
}

run "rejects_unknown_servers_sub_plan" {
  command = plan
  variables {
    plans = { VirtualMachines = { tier = "Standard", sub_plan = "P3" } }
  }
  expect_failures = [var.plans]
}

run "rejects_empty_extension_name" {
  command = plan
  variables {
    plans = { CloudPosture = { tier = "Standard", extensions = { " " = { enabled = true } } } }
  }
  expect_failures = [var.plans]
}

run "rejects_bad_subscription_id" {
  command = plan
  variables {
    subscription_ids = ["/subscriptions/not-a-guid"]
  }
  expect_failures = [var.subscription_ids]
}

run "rejects_duplicate_subscription" {
  command = plan
  variables {
    subscription_ids = ["/subscriptions/00000000-0000-0000-0000-000000000001", "00000000-0000-0000-0000-000000000001"]
  }
  expect_failures = [var.subscription_ids]
}

run "rejects_override_for_unlisted_subscription" {
  command = plan
  variables {
    subscription_overrides = { "00000000-0000-0000-0000-000000000099" = { excluded_plans = ["Arm"] } }
  }
  expect_failures = [var.subscription_overrides]
}

run "rejects_override_unknown_plan" {
  command = plan
  variables {
    subscription_overrides = { "00000000-0000-0000-0000-000000000001" = { excluded_plans = ["Servers"] } }
  }
  expect_failures = [var.subscription_overrides]
}

run "rejects_override_bad_plan" {
  command = plan
  variables {
    subscription_overrides = { "00000000-0000-0000-0000-000000000001" = { plans = { VirtualMachines = { tier = "Free", sub_plan = "P2" } } } }
  }
  expect_failures = [var.subscription_overrides]
}

run "rejects_override_bad_contact" {
  command = plan
  variables {
    subscription_overrides = { "00000000-0000-0000-0000-000000000001" = { security_contact = { notification_roles = ["Reader"] } } }
  }
  expect_failures = [var.subscription_overrides]
}

run "rejects_override_bad_setting" {
  command = plan
  variables {
    subscription_overrides = { "00000000-0000-0000-0000-000000000001" = { settings = { Defender = true } } }
  }
  expect_failures = [var.subscription_overrides]
}

run "rejects_override_bad_workspace" {
  command = plan
  variables {
    subscription_overrides = { "00000000-0000-0000-0000-000000000001" = { workspace_id = "log-ldo-uks-tst-01" } }
  }
  expect_failures = [var.subscription_overrides]
}

run "rejects_override_bad_vulnerability_provider" {
  command = plan
  variables {
    subscription_overrides = { "00000000-0000-0000-0000-000000000001" = { server_vulnerability_assessment_provider = "Qualys" } }
  }
  expect_failures = [var.subscription_overrides]
}

run "rejects_bad_contact_email" {
  command = plan
  variables {
    security_contact = { emails = ["a@example.com;b@example.com"] }
  }
  expect_failures = [var.security_contact]
}

run "rejects_bad_contact_role" {
  command = plan
  variables {
    security_contact = { emails = ["soc@example.com"], notification_roles = ["Reader"] }
  }
  expect_failures = [var.security_contact]
}

run "rejects_bad_alert_severity" {
  command = plan
  variables {
    security_contact = { emails = ["soc@example.com"], alert_minimal_severity = "Critical" }
  }
  expect_failures = [var.security_contact]
}

run "rejects_bad_attack_path_risk" {
  command = plan
  variables {
    security_contact = { emails = ["soc@example.com"], attack_path_minimal_risk_level = "Severe" }
  }
  expect_failures = [var.security_contact]
}

run "rejects_unknown_setting" {
  command = plan
  variables {
    settings = { Defender = true }
  }
  expect_failures = [var.settings]
}

run "rejects_bad_workspace_id" {
  command = plan
  variables {
    workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/st"
  }
  expect_failures = [var.workspace_id]
}

run "rejects_unknown_vulnerability_provider" {
  command = plan
  variables {
    server_vulnerability_assessment_provider = "Qualys"
  }
  expect_failures = [var.server_vulnerability_assessment_provider]
}

run "rejects_bad_api_version" {
  command = plan
  variables {
    pricing_api_version = "latest"
  }
  expect_failures = [var.pricing_api_version]
}
