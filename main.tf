# -------------------------------------------------------------------------------------------------
# Microsoft Defender for Cloud, the subscription baseline across many subscriptions.
#
# azurerm sets Defender for Cloud through its provider block's subscription, so one module call
# covers one subscription. azapi takes the subscription in each resource's parent_id, so one call
# here covers a list of subscriptions, and reaches the parts of the API azurerm does not expose
# (enforce on plans, role and attack path notifications on the security contact). Everything here
# is subscription scope; plans on individual resources are the
# libre-devops/defender-for-cloud-resources/azapi module's job.
#
# Two kinds of resource, by what ARM allows:
#
#   azapi_update_resource  Subscription plans (Microsoft.Security/pricings) and integration settings
#                          (Microsoft.Security/settings). Both always exist and ARM has no DELETE for
#                          them at subscription scope, so they are updated in place. Removing one
#                          from Terraform optionally resets it with a destroy-time PUT
#                          (var.reset_on_destroy), through an azapi_resource_action.
#   azapi_resource         The security contact, the workspace setting and the server vulnerability
#                          assessment setting, which ARM can delete.
# -------------------------------------------------------------------------------------------------

locals {
  # /subscriptions/<guid> or a bare GUID in, lower case GUIDs out, so keys and ids are stable.
  subscriptions = [for s in var.subscription_ids : lower(trimprefix(s, "/subscriptions/"))]
  overrides     = { for k, v in var.subscription_overrides : lower(trimprefix(k, "/subscriptions/")) => v }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  # The extensions Microsoft documents (the 2026-07-01 pricings API, plus ContainerIntegrityContribution
  # from its Containers example) and the plans each is documented for. Only used to warn.
  documented_extensions = {
    AgentlessDiscoveryForKubernetes             = ["CloudPosture", "Containers"]
    AgentlessVmScanning                         = ["CloudPosture", "Containers", "VirtualMachines"]
    AIPromptEvidence                            = ["AI"]
    ContainerIntegrityContribution              = ["Containers"]
    ContainerRegistriesVulnerabilityAssessments = ["CloudPosture", "Containers"]
    ContainerSensor                             = ["Containers"]
    EntraPermissionsManagement                  = ["CloudPosture"]
    FileIntegrityMonitoring                     = ["VirtualMachines"]
    MdeDesignatedSubscription                   = ["VirtualMachines"]
    OnUploadMalwareScanning                     = ["StorageAccounts"]
    SensitiveDataDiscovery                      = ["CloudPosture", "StorageAccounts"]
  }

  # -- Subscription plans ---------------------------------------------------------------------------

  # Each subscription's plans: the baseline, with override entries replacing baseline entries of the
  # same name, less the plans the subscription excludes.
  subscription_plans = {
    for sub in local.subscriptions : sub => {
      for name, plan in merge(var.plans, try(local.overrides[sub].plans, {})) :
      name => plan if !contains(try(tolist(local.overrides[sub].excluded_plans), []), name)
    }
  }

  # One entry per subscription and plan, keyed "<subscription guid>/<plan>".
  plans = merge([
    for sub, plans in local.subscription_plans : {
      for name, p in plans : "${sub}/${name}" => {
        subscription_id = "/subscriptions/${sub}"
        name            = name
        tier            = p.tier
        sub_plan        = p.sub_plan
        enforce         = p.enforce
        extensions      = p.extensions
        # The API's own field names. sub_plan, enforce and extensions are left out when unset, so the
        # service keeps its values for them.
        body = {
          properties = merge(
            { pricingTier = p.tier },
            p.sub_plan == null ? {} : { subPlan = p.sub_plan },
            p.enforce == null ? {} : { enforce = p.enforce ? "True" : "False" },
            length(p.extensions) == 0 ? {} : {
              extensions = [
                for en, e in p.extensions : merge(
                  { name = en, isEnabled = e.enabled ? "True" : "False" },
                  length(e.additional_properties) == 0 ? {} : { additionalExtensionProperties = e.additional_properties },
                )
              ]
            },
          )
        }
      }
    }
  ]...)

  # -- Integration settings -------------------------------------------------------------------------

  settings = merge([
    for sub in local.subscriptions : {
      for name, enabled in merge(var.settings, try(local.overrides[sub].settings, {})) : "${sub}/${name}" => {
        subscription_id = "/subscriptions/${sub}"
        name            = name
        enabled         = enabled
        # Sentinel is the one alert sync setting; the Defender for Cloud Apps and Defender for Endpoint
        # integrations are data export settings.
        kind = name == "Sentinel" ? "AlertSyncSettings" : "DataExportSettings"
      }
    }
  ]...)

  # -- Security contacts ----------------------------------------------------------------------------

  override_contacts = { for sub in local.subscriptions : sub => try(local.overrides[sub].security_contact, null) }
  security_contacts = {
    for sub in local.subscriptions : sub => (local.override_contacts[sub] == null ? var.security_contact : local.override_contacts[sub])
    if(local.override_contacts[sub] == null ? var.security_contact : local.override_contacts[sub]) != null
  }

  # -- Workspace and vulnerability assessment settings ----------------------------------------------

  workspaces = {
    for sub in local.subscriptions : sub => try(coalesce(try(local.overrides[sub].workspace_id, null), var.workspace_id), null)
    if try(coalesce(try(local.overrides[sub].workspace_id, null), var.workspace_id), null) != null
  }

  vulnerability_assessment_providers = {
    for sub in local.subscriptions : sub => try(coalesce(try(local.overrides[sub].server_vulnerability_assessment_provider, null), var.server_vulnerability_assessment_provider), null)
    if try(coalesce(try(local.overrides[sub].server_vulnerability_assessment_provider, null), var.server_vulnerability_assessment_provider), null) != null
  }
}

# -- Subscription plans ---------------------------------------------------------------------------

resource "azapi_update_resource" "plan" {
  for_each = local.plans

  type      = "Microsoft.Security/pricings@${var.pricing_api_version}"
  parent_id = each.value.subscription_id
  name      = each.value.name
  body      = each.value.body

  # The service adds extensions of its own when a plan is turned on. Match extensions by name and
  # leave alone any the configuration does not list, so they do not show as drift.
  list_unique_id_property    = { "properties.extensions" = "name" }
  ignore_other_items_in_list = ["properties.extensions"]

  response_export_values = {
    pricing_tier              = "properties.pricingTier"
    sub_plan                  = "properties.subPlan"
    free_trial_remaining_time = "properties.freeTrialRemainingTime"
    resources_coverage_status = "properties.resourcesCoverageStatus"
    deprecated                = "properties.deprecated"
    replaced_by               = "properties.replacedBy"
  }

  # The pricings API takes one update per subscription at a time (the azurerm provider locks on the
  # subscription for the same reason), so plan changes within a subscription run one after another.
  locks = ["${each.value.subscription_id}/providers/Microsoft.Security/pricings"]

  retry = local.retry

  timeouts {
    create = var.timeouts.create
    read   = var.timeouts.read
    update = var.timeouts.update
    delete = var.timeouts.delete
  }
}

# ARM has no DELETE for a subscription plan, so azapi_update_resource does nothing on destroy. This
# action does the reset instead: on destroy it puts the plan back to Free, or, with
# reset_on_destroy.plans = false, only reads it. method and body change in place (azapi stores
# them without calling Azure), so switching the reset off never fires it.
resource "azapi_resource_action" "plan_reset" {
  for_each = local.plans

  type        = "Microsoft.Security/pricings@${var.pricing_api_version}"
  resource_id = "${each.value.subscription_id}/providers/Microsoft.Security/pricings/${each.value.name}"
  method      = var.reset_on_destroy.plans ? "PUT" : "GET"
  body        = var.reset_on_destroy.plans ? { properties = { pricingTier = "Free" } } : null
  when        = "destroy"

  locks = ["${each.value.subscription_id}/providers/Microsoft.Security/pricings"]

  retry = local.retry

  timeouts {
    create = var.timeouts.create
    read   = var.timeouts.read
    update = var.timeouts.update
    delete = var.timeouts.delete
  }
}

# -- Integration settings -------------------------------------------------------------------------

resource "azapi_update_resource" "setting" {
  for_each = local.settings

  type      = "Microsoft.Security/settings@${var.setting_api_version}"
  parent_id = each.value.subscription_id
  name      = each.value.name

  body = {
    kind = each.value.kind
    properties = {
      enabled = each.value.enabled
    }
  }

  response_export_values = {
    enabled = "properties.enabled"
  }

  retry = local.retry

  timeouts {
    create = var.timeouts.create
    read   = var.timeouts.read
    update = var.timeouts.update
    delete = var.timeouts.delete
  }
}

# The same pattern as plan_reset: ARM has no DELETE for a setting, so destroy puts it back to
# enabled = false, or only reads it with reset_on_destroy.settings = false.
resource "azapi_resource_action" "setting_reset" {
  for_each = local.settings

  type        = "Microsoft.Security/settings@${var.setting_api_version}"
  resource_id = "${each.value.subscription_id}/providers/Microsoft.Security/settings/${each.value.name}"
  method      = var.reset_on_destroy.settings ? "PUT" : "GET"
  body        = var.reset_on_destroy.settings ? { kind = each.value.kind, properties = { enabled = false } } : null
  when        = "destroy"

  retry = local.retry

  timeouts {
    create = var.timeouts.create
    read   = var.timeouts.read
    update = var.timeouts.update
    delete = var.timeouts.delete
  }
}

# -- Security contacts ----------------------------------------------------------------------------

# The only name ARM accepts is "default": one contact configuration per subscription.
resource "azapi_resource" "security_contact" {
  for_each = local.security_contacts

  type      = "Microsoft.Security/securityContacts@${var.security_contact_api_version}"
  name      = "default"
  parent_id = "/subscriptions/${each.key}"

  body = {
    properties = merge(
      {
        emails    = join(";", each.value.emails)
        isEnabled = each.value.enabled
        notificationsByRole = {
          state = length(each.value.notification_roles) > 0 ? "On" : "Off"
          roles = each.value.notification_roles
        }
        notificationsSources = [
          for s in [
            { sourceType = "Alert", minimalSeverity = each.value.alert_minimal_severity },
            { sourceType = "AttackPath", minimalRiskLevel = each.value.attack_path_minimal_risk_level },
          ] : s if(s.sourceType == "Alert" ? each.value.alert_minimal_severity : each.value.attack_path_minimal_risk_level) != "Off"
        ]
      },
      each.value.phone == null ? {} : { phone = each.value.phone },
    )
  }

  # ARM may return the notification sources in its own order: match them by type.
  list_unique_id_property = { "properties.notificationsSources" = "sourceType" }

  schema_validation_enabled = var.schema_validation_enabled

  retry = local.retry

  timeouts {
    create = var.timeouts.create
    read   = var.timeouts.read
    update = var.timeouts.update
    delete = var.timeouts.delete
  }
}

# -- Workspace setting ----------------------------------------------------------------------------

# A custom workspace for the subscription. Destroying it deletes the setting, which the API
# describes as new machines reporting to the default workspace.
resource "azapi_resource" "workspace_setting" {
  for_each = local.workspaces

  type      = "Microsoft.Security/workspaceSettings@${var.workspace_setting_api_version}"
  name      = "default"
  parent_id = "/subscriptions/${each.key}"

  body = {
    properties = {
      workspaceId = each.value
      scope       = "/subscriptions/${each.key}"
    }
  }

  schema_validation_enabled = var.schema_validation_enabled

  retry = local.retry

  timeouts {
    create = var.timeouts.create
    read   = var.timeouts.read
    update = var.timeouts.update
    delete = var.timeouts.delete
  }
}

# -- Server vulnerability assessment setting ------------------------------------------------------

resource "azapi_resource" "server_vulnerability_assessment" {
  for_each = local.vulnerability_assessment_providers

  type      = "Microsoft.Security/serverVulnerabilityAssessmentsSettings@${var.server_vulnerability_assessment_api_version}"
  name      = "azureServersSetting"
  parent_id = "/subscriptions/${each.key}"

  body = {
    kind = "AzureServersSetting"
    properties = {
      selectedProvider = each.value
    }
  }

  schema_validation_enabled = var.schema_validation_enabled

  retry = local.retry

  timeouts {
    create = var.timeouts.create
    read   = var.timeouts.read
    update = var.timeouts.update
    delete = var.timeouts.delete
  }
}
