variable "plans" {
  description = <<DESC
Defender plans for every subscription in subscription_ids, keyed by plan name (the pricing name ARM
uses): AI, Api, AppServices, Arm, CloudPosture, ContainerRegistry, Containers, CosmosDbs, Dns,
KeyVaults, KubernetesService, OpenSourceRelationalDatabases, SqlServers, SqlServerVirtualMachines,
StorageAccounts or VirtualMachines. ContainerRegistry and KubernetesService are deprecated in favour
of Containers, and Dns in favour of VirtualMachines.

Every Standard plan is billed. See the README's Cost section.

- tier: Free or Standard. Required, so turning a plan on is always an explicit choice.
- sub_plan: for a Standard plan with more than one sub-plan, for example P1 or P2 for
  VirtualMachines, or DefenderForStorageV2 for StorageAccounts. Left out, the service applies the
  full plan.
- enforce: true stops resources under the subscription overriding the plan; false allows it. Left
  out, the service keeps its current value.
- extensions: plan extensions keyed by name (for example AgentlessVmScanning or
  OnUploadMalwareScanning), each with enabled and optional additional_properties (string values,
  for example CapGBPerMonthPerStorageAccount = "5000"). Only the extensions listed are managed: the
  service adds others itself, and those are left alone. To turn an extension off, set
  enabled = false; removing it from the map stops managing it and leaves it as it was.

Removing a plan from this map, or excluding it for a subscription, resets it to Free when
reset_on_destroy.plans is true (the default).
DESC
  type = map(object({
    tier     = string
    sub_plan = optional(string)
    enforce  = optional(bool)
    extensions = optional(map(object({
      enabled               = bool
      additional_properties = optional(map(string), {})
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.plans) : contains(["AI", "Api", "AppServices", "Arm", "CloudPosture", "ContainerRegistry", "Containers", "CosmosDbs", "Dns", "KeyVaults", "KubernetesService", "OpenSourceRelationalDatabases", "SqlServers", "SqlServerVirtualMachines", "StorageAccounts", "VirtualMachines"], name)])
    error_message = "Each plans key must be a Defender plan name: AI, Api, AppServices, Arm, CloudPosture, ContainerRegistry, Containers, CosmosDbs, Dns, KeyVaults, KubernetesService, OpenSourceRelationalDatabases, SqlServers, SqlServerVirtualMachines, StorageAccounts or VirtualMachines."
  }

  validation {
    condition     = alltrue([for p in values(var.plans) : contains(["Free", "Standard"], p.tier)])
    error_message = "Each plan's tier must be Free or Standard."
  }

  validation {
    condition     = alltrue([for p in values(var.plans) : p.tier == "Standard" || (p.sub_plan == null && length(p.extensions) == 0)])
    error_message = "sub_plan and extensions only apply to a Standard plan; a Free plan takes neither."
  }

  validation {
    condition     = alltrue([for name, p in var.plans : name != "VirtualMachines" || p.sub_plan == null || contains(["P1", "P2"], coalesce(p.sub_plan, "P2"))])
    error_message = "The VirtualMachines plan's sub_plan must be P1 or P2."
  }

  validation {
    condition = alltrue(flatten([
      for p in values(var.plans) : [for name in keys(p.extensions) : length(trimspace(name)) > 0]
    ]))
    error_message = "Every extension needs a non-empty name."
  }
}

variable "pricing_api_version" {
  description = "API version for Microsoft.Security/pricings, used for the subscription plans and for their reset to Free on destroy. 2026-07-01 is the newest stable version."
  type        = string
  default     = "2026-07-01"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}(-preview)?$", var.pricing_api_version))
    error_message = "pricing_api_version must look like 2026-07-01 or 2023-12-01-preview."
  }
}

variable "reset_on_destroy" {
  description = <<DESC
What happens when Terraform stops managing a subscription plan or setting (its entry is removed,
the subscription leaves subscription_ids, a plan is excluded, or the module is destroyed). ARM has
no DELETE for either at subscription scope, so the module resets them with a PUT instead.

- plans: true (default) puts the plan back to Free, which stops billing and matches what the azurerm
  module does on delete. Turning off Defender for Servers can start automatic offboarding of eligible
  servers. false leaves the plan exactly as it was.
- settings: true (default) puts the integration setting back to enabled = false. false leaves it.

Security contacts, workspace settings and server vulnerability assessment settings can be deleted,
so they are deleted.
DESC
  type = object({
    plans    = optional(bool, true)
    settings = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "retry_error_message_regex" {
  description = "Error messages that make azapi retry a request, as regular expressions: throttling and an operation already running on the same scope by default. Set null to turn retries off."
  type        = list(string)
  default     = ["(?i)too many requests", "(?i)AnotherOperationInProgress", "(?i)another operation is in progress"]
}

variable "schema_validation_enabled" {
  description = "Whether azapi validates the type and body of the security contact, workspace setting and server vulnerability assessment setting against the schema embedded in the provider. That schema only knows the api-versions its azapi release shipped with, so an api-version newer than your azapi needs this set to false (or a newer azapi). Subscription plans and integration settings are azapi_update_resource, which azapi does not validate."
  type        = bool
  default     = true
  nullable    = false
}

variable "security_contact" {
  description = <<DESC
The "default" security contact for every subscription in subscription_ids: who Defender for Cloud
emails about alerts and attack paths. null (default) leaves contacts alone. The defaults match
Microsoft's own default (subscription owners, for high severity alerts and attack paths).

- emails: addresses to notify.
- phone: a phone number for the contact.
- enabled: whether the contact is enabled.
- notification_roles: notify everyone holding these roles on the subscription: AccountAdmin,
  ServiceAdmin, Owner or Contributor. An empty list turns role notifications off.
- alert_minimal_severity: email about alerts of this severity or higher: Low, Medium or High.
  Off sends no alert emails.
- attack_path_minimal_risk_level: email about attack paths of this risk level or higher: Low,
  Medium, High or Critical. Off sends no attack path emails.

The azurerm provider cannot set roles or attack path notifications.
DESC
  type = object({
    emails                         = optional(list(string), [])
    phone                          = optional(string)
    enabled                        = optional(bool, true)
    notification_roles             = optional(list(string), ["Owner"])
    alert_minimal_severity         = optional(string, "High")
    attack_path_minimal_risk_level = optional(string, "High")
  })
  default = null

  validation {
    condition     = var.security_contact == null || alltrue([for e in try(var.security_contact.emails, []) : can(regex("^[^@;,\\s]+@[^@;,\\s]+\\.[^@;,\\s]+$", e))])
    error_message = "Each security_contact email must be a single address, without spaces, commas or semicolons."
  }

  validation {
    condition     = var.security_contact == null || alltrue([for r in try(var.security_contact.notification_roles, []) : contains(["AccountAdmin", "ServiceAdmin", "Owner", "Contributor"], r)])
    error_message = "security_contact.notification_roles may only contain AccountAdmin, ServiceAdmin, Owner or Contributor."
  }

  validation {
    condition     = var.security_contact == null || contains(["Low", "Medium", "High", "Off"], try(var.security_contact.alert_minimal_severity, ""))
    error_message = "security_contact.alert_minimal_severity must be Low, Medium, High or Off."
  }

  validation {
    condition     = var.security_contact == null || contains(["Low", "Medium", "High", "Critical", "Off"], try(var.security_contact.attack_path_minimal_risk_level, ""))
    error_message = "security_contact.attack_path_minimal_risk_level must be Low, Medium, High, Critical or Off."
  }
}

variable "security_contact_api_version" {
  description = "API version for Microsoft.Security/securityContacts. 2023-12-01-preview is the newest, and the first with attack path notifications; there is no stable version that has them."
  type        = string
  default     = "2023-12-01-preview"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}(-preview)?$", var.security_contact_api_version))
    error_message = "security_contact_api_version must look like 2026-07-01 or 2023-12-01-preview."
  }
}

variable "server_vulnerability_assessment_api_version" {
  description = "API version for Microsoft.Security/serverVulnerabilityAssessmentsSettings."
  type        = string
  default     = "2023-05-01"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}(-preview)?$", var.server_vulnerability_assessment_api_version))
    error_message = "server_vulnerability_assessment_api_version must look like 2026-07-01 or 2023-12-01-preview."
  }
}

variable "server_vulnerability_assessment_provider" {
  description = "The vulnerability assessment provider for Azure servers in every subscription in subscription_ids. MdeTvm (Microsoft Defender Vulnerability Management) is the only value the API accepts. null (default) leaves the setting alone."
  type        = string
  default     = null

  validation {
    condition     = var.server_vulnerability_assessment_provider == null || var.server_vulnerability_assessment_provider == "MdeTvm"
    error_message = "server_vulnerability_assessment_provider must be MdeTvm or null."
  }
}

variable "setting_api_version" {
  description = "API version for Microsoft.Security/settings (the integration settings)."
  type        = string
  default     = "2022-05-01"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}(-preview)?$", var.setting_api_version))
    error_message = "setting_api_version must look like 2026-07-01 or 2023-12-01-preview."
  }
}

variable "settings" {
  description = <<DESC
Integration settings for every subscription in subscription_ids, keyed by setting name, each true
(enabled) or false. Names and meanings as Microsoft defines them:

- MCAS: integration with Microsoft Defender for Cloud Apps.
- WDATP: integration with Microsoft Defender for Endpoint.
- WDATP_EXCLUDE_LINUX_PUBLIC_PREVIEW: the Defender for Endpoint integration that excludes the Linux
  public preview.
- WDATP_UNIFIED_SOLUTION: integration with the Defender for Endpoint unified agent solution.
- Sentinel: integration with Microsoft Sentinel (alert sync).

Removing a setting puts it back to false when reset_on_destroy.settings is true (the default).
DESC
  type        = map(bool)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for name in keys(var.settings) : contains(["MCAS", "WDATP", "WDATP_EXCLUDE_LINUX_PUBLIC_PREVIEW", "WDATP_UNIFIED_SOLUTION", "Sentinel"], name)])
    error_message = "Each settings key must be MCAS, WDATP, WDATP_EXCLUDE_LINUX_PUBLIC_PREVIEW, WDATP_UNIFIED_SOLUTION or Sentinel."
  }
}

variable "subscription_ids" {
  description = "The subscriptions the baseline (plans, security_contact, settings, workspace_id and server_vulnerability_assessment_provider) applies to, as subscription resource ids (/subscriptions/<guid>, as data.azurerm_subscription returns) or bare GUIDs."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for s in var.subscription_ids : can(regex("^(/subscriptions/)?[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", s))])
    error_message = "Each subscription_ids entry must be /subscriptions/<guid> or a bare GUID."
  }

  validation {
    condition     = length(distinct([for s in var.subscription_ids : lower(trimprefix(s, "/subscriptions/"))])) == length(var.subscription_ids)
    error_message = "subscription_ids lists the same subscription more than once."
  }
}

variable "subscription_overrides" {
  description = <<DESC
Per-subscription changes to the baseline, keyed by a subscription in subscription_ids (in the same
form, /subscriptions/<guid> or a bare GUID). Every attribute is optional, and left out it means
"use the baseline".

- plans: plan entries that replace the baseline entry of the same name for this subscription
  (whole entries, not single attributes), or add a plan the baseline does not have.
- excluded_plans: baseline plans this subscription does not get. An excluded plan that was managed
  before is reset as reset_on_destroy.plans says.
- security_contact: replaces the baseline security_contact for this subscription.
- settings: merged over the baseline settings, so one setting can differ.
- workspace_id: replaces the baseline workspace_id.
- server_vulnerability_assessment_provider: replaces the baseline provider.

For anything an override cannot express, such as leaving one concern unmanaged in one subscription,
call the module a second time for those subscriptions.
DESC
  type = map(object({
    plans = optional(map(object({
      tier     = string
      sub_plan = optional(string)
      enforce  = optional(bool)
      extensions = optional(map(object({
        enabled               = bool
        additional_properties = optional(map(string), {})
      })), {})
    })), {})
    excluded_plans = optional(set(string), [])
    security_contact = optional(object({
      emails                         = optional(list(string), [])
      phone                          = optional(string)
      enabled                        = optional(bool, true)
      notification_roles             = optional(list(string), ["Owner"])
      alert_minimal_severity         = optional(string, "High")
      attack_path_minimal_risk_level = optional(string, "High")
    }))
    settings                                 = optional(map(bool), {})
    workspace_id                             = optional(string)
    server_vulnerability_assessment_provider = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for k in keys(var.subscription_overrides) : contains([for s in var.subscription_ids : lower(trimprefix(s, "/subscriptions/"))], lower(trimprefix(k, "/subscriptions/")))
    ])
    error_message = "Each subscription_overrides key must be a subscription listed in subscription_ids."
  }

  validation {
    condition = alltrue(flatten([
      for o in values(var.subscription_overrides) : [
        for name in concat(keys(o.plans), tolist(o.excluded_plans)) : contains(["AI", "Api", "AppServices", "Arm", "CloudPosture", "ContainerRegistry", "Containers", "CosmosDbs", "Dns", "KeyVaults", "KubernetesService", "OpenSourceRelationalDatabases", "SqlServers", "SqlServerVirtualMachines", "StorageAccounts", "VirtualMachines"], name)
      ]
    ]))
    error_message = "Every plan named in subscription_overrides (plans or excluded_plans) must be a Defender plan name, as for plans."
  }

  validation {
    condition = alltrue(flatten([
      for o in values(var.subscription_overrides) : [
        for name, p in o.plans : contains(["Free", "Standard"], p.tier) && (p.tier == "Standard" || (p.sub_plan == null && length(p.extensions) == 0)) && (name != "VirtualMachines" || p.sub_plan == null || contains(["P1", "P2"], coalesce(p.sub_plan, "P2")))
      ]
    ]))
    error_message = "Override plans follow the same rules as plans: tier Free or Standard, sub_plan and extensions only on Standard, and P1 or P2 for VirtualMachines."
  }

  validation {
    condition = alltrue([
      for o in values(var.subscription_overrides) : o.security_contact == null || (
        alltrue([for e in try(o.security_contact.emails, []) : can(regex("^[^@;,\\s]+@[^@;,\\s]+\\.[^@;,\\s]+$", e))]) &&
        alltrue([for r in try(o.security_contact.notification_roles, []) : contains(["AccountAdmin", "ServiceAdmin", "Owner", "Contributor"], r)]) &&
        contains(["Low", "Medium", "High", "Off"], try(o.security_contact.alert_minimal_severity, "")) &&
        contains(["Low", "Medium", "High", "Critical", "Off"], try(o.security_contact.attack_path_minimal_risk_level, ""))
      )
    ])
    error_message = "An override security_contact follows the same rules as security_contact: single email addresses, roles AccountAdmin, ServiceAdmin, Owner or Contributor, severity Low, Medium, High or Off, risk level Low, Medium, High, Critical or Off."
  }

  validation {
    condition = alltrue(flatten([
      for o in values(var.subscription_overrides) : [for name in keys(o.settings) : contains(["MCAS", "WDATP", "WDATP_EXCLUDE_LINUX_PUBLIC_PREVIEW", "WDATP_UNIFIED_SOLUTION", "Sentinel"], name)]
    ]))
    error_message = "Override settings keys must be MCAS, WDATP, WDATP_EXCLUDE_LINUX_PUBLIC_PREVIEW, WDATP_UNIFIED_SOLUTION or Sentinel."
  }

  validation {
    condition = alltrue([
      for o in values(var.subscription_overrides) : o.workspace_id == null || can(regex("(?i)^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.OperationalInsights/workspaces/[^/]+$", coalesce(o.workspace_id, "-")))
    ])
    error_message = "An override workspace_id must be a Log Analytics workspace resource id."
  }

  validation {
    condition     = alltrue([for o in values(var.subscription_overrides) : o.server_vulnerability_assessment_provider == null || o.server_vulnerability_assessment_provider == "MdeTvm"])
    error_message = "An override server_vulnerability_assessment_provider must be MdeTvm."
  }
}

variable "timeouts" {
  description = "Timeouts for every azapi resource the module manages. Unset keys keep azapi's defaults."
  type = object({
    create = optional(string)
    read   = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default  = {}
  nullable = false
}

variable "workspace_id" {
  description = "The Log Analytics workspace that Defender for Cloud's workspace setting points every subscription in subscription_ids at (a custom workspace instead of the default one). The API describes it as where the Log Analytics agent stores security data, and Microsoft retired that agent in 2024, so set it only if something in your estate still relies on it. null (default) leaves the setting alone."
  type        = string
  default     = null

  validation {
    condition     = var.workspace_id == null || can(regex("(?i)^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.OperationalInsights/workspaces/[^/]+$", coalesce(var.workspace_id, "-")))
    error_message = "workspace_id must be a Log Analytics workspace resource id."
  }
}

variable "workspace_setting_api_version" {
  description = "API version for Microsoft.Security/workspaceSettings. ARM also lists 2019-01-01, but azure-rest-api-specs defines only 2017-08-01-preview and azapi 2.14's embedded schema refuses 2019-01-01, so 2017-08-01-preview stays the default. To try 2019-01-01, set it here with schema_validation_enabled = false."
  type        = string
  default     = "2017-08-01-preview"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}(-preview)?$", var.workspace_setting_api_version))
    error_message = "workspace_setting_api_version must look like 2026-07-01 or 2023-12-01-preview."
  }
}
