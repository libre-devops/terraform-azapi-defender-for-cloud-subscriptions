<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>


# Terraform AzAPI Defender for Cloud Subscriptions

Microsoft Defender for Cloud's subscription baseline, applied to many subscriptions in one call:
Defender plans and their extensions, the security contact, the integration settings, the workspace
setting and the server vulnerability assessment setting. Built on the
[Azure/azapi](https://registry.terraform.io/providers/Azure/azapi/latest) provider. Everything it
manages is subscription scope.

[![CI](https://github.com/libre-devops/terraform-azapi-defender-for-cloud-subscriptions/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azapi-defender-for-cloud-subscriptions/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azapi-defender-for-cloud-subscriptions?sort=semver&label=release)](https://github.com/libre-devops/terraform-azapi-defender-for-cloud-subscriptions/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azapi-defender-for-cloud-subscriptions)](./LICENSE)

---

## Cost

**Defender plans are billed.** Every plan set to `Standard` is charged per protected resource (per
server, per storage account, per database and so on) in every subscription it is applied to, so one
`plans` entry here multiplies across `subscription_ids`. Some plans start with a free trial per
subscription; the API reports what is left of it, and the `plans` output passes that on as
`free_trial_remaining_time`. Prices are on Microsoft's
[Defender for Cloud pricing page](https://azure.microsoft.com/pricing/details/defender-for-cloud/).

- `tier` has no default: turning a plan on is always written down.
- The `standard_plans` output lists the billable plans per subscription, for review in a pull request.
- By default, a plan Terraform stops managing is put back to `Free` (see
  [When Terraform stops managing something](#when-terraform-stops-managing-something)).
- Nothing in this repository applies the module. CI runs offline checks only (no live self-test, no
  deploy workflow), the tests run against a mocked provider, the minimal example turns on no plan,
  and `just apply` and `just e2e` refuse to run unless `DEFENDER_ACCEPT_BILLING=yes` is set.

## Which module to use

| | This module | [terraform-azurerm-defender-for-cloud](https://github.com/libre-devops/terraform-azurerm-defender-for-cloud) |
|---|---|---|
| Subscriptions per call | Any number: azapi names the subscription in each resource | One: azurerm takes it from the provider block |
| Plans, extensions, enforce | Yes, with per-subscription overrides | Yes (no enforce) |
| Security contact | Addresses, roles, alert and attack path thresholds | Address, phone, alerts only |
| Integration settings, workspace, vulnerability assessment provider | Yes | Yes |
| Continuous export, custom assessments, Defender for Storage per account | No | Yes |

Use this module for many subscriptions, or for enforce and the newer contact options. Use the
azurerm module for a single subscription, and for continuous export, custom assessments and
per-account Defender for Storage settings, which this module leaves to it. Do not manage the same
plan or setting from both.

**Plans on individual resources** (Defender for Servers Plan 1 on one machine, or a machine kept out
of a subscription-wide plan) are not subscription scope, so they are not here: use
[terraform-azapi-defender-for-cloud-resources](https://github.com/libre-devops/terraform-azapi-defender-for-cloud-resources)
(`libre-devops/defender-for-cloud-resources/azapi`, input `resource_pricings`). If a subscription
plan sets `enforce = true`, resources under it cannot override that plan.

## Usage

```hcl
data "azurerm_subscription" "current" {}

module "defender_for_cloud_subscriptions" {
  source  = "libre-devops/defender-for-cloud-subscriptions/azapi"
  version = "~> 4.0"

  subscription_ids = concat([data.azurerm_subscription.current.id], var.landing_zone_subscription_ids)

  plans = {
    CloudPosture    = { tier = "Standard" }
    VirtualMachines = { tier = "Standard", sub_plan = "P2" }
    KeyVaults       = { tier = "Standard" }
  }

  subscription_overrides = {
    (var.sandbox_subscription_id) = {
      plans          = { VirtualMachines = { tier = "Standard", sub_plan = "P1" } }
      excluded_plans = ["KeyVaults"]
    }
  }

  security_contact = {
    emails                 = var.security_contact_emails
    alert_minimal_severity = "Medium"
  }

  settings = { WDATP = true, MCAS = true }

  server_vulnerability_assessment_provider = "MdeTvm"
}
```

See [`examples/complete`](./examples/complete) for every input in use.

## What it manages

| Concern | ARM type | Default api-version | Terraform resource | When Terraform stops managing it |
|---|---|---|---|---|
| Subscription plans | `Microsoft.Security/pricings` | `2026-07-01` | `azapi_update_resource` | Reset to `Free` (optional) |
| Integration settings | `Microsoft.Security/settings` | `2022-05-01` | `azapi_update_resource` | Reset to disabled (optional) |
| Security contact | `Microsoft.Security/securityContacts` | `2023-12-01-preview` | `azapi_resource` | Deleted |
| Workspace setting | `Microsoft.Security/workspaceSettings` | `2017-08-01-preview` | `azapi_resource` | Deleted |
| Server vulnerability assessment | `Microsoft.Security/serverVulnerabilityAssessmentsSettings` | `2023-05-01` | `azapi_resource` | Deleted |

## Plans

`plans` is the baseline for every subscription in `subscription_ids`, keyed by the plan's ARM name:
AI, Api, AppServices, Arm, CloudPosture, ContainerRegistry, Containers, CosmosDbs, Dns, KeyVaults,
KubernetesService, OpenSourceRelationalDatabases, SqlServers, SqlServerVirtualMachines,
StorageAccounts and VirtualMachines (the plans a subscription reports). ContainerRegistry and
KubernetesService are deprecated in favour of Containers, and Dns in favour of VirtualMachines; a
check warns if one is turned on. Subscriptions also report two plans Microsoft manages itself,
Discovery and FoundationalCspm, which the module does not offer.

- **Overrides.** `subscription_overrides` changes the baseline for one subscription. An override
  plan replaces the baseline entry of the same name whole (or adds a plan), and `excluded_plans`
  removes baseline plans from that subscription.
- **Sub-plans.** VirtualMachines takes `P1` or `P2`. Other plans take the sub-plan names Microsoft
  gives them, such as `DefenderForStorageV2` for StorageAccounts, which the module passes through.
  Left out, the service applies the full plan.
- **Extensions.** Only the extensions you list are managed. When a plan is turned on, the service
  enables extensions of its own, and the module leaves those alone rather than showing them as
  drift. To turn one off, list it with `enabled = false`; removing it from your map stops managing it
  and leaves it as it was. `additional_properties` values are strings, as the API's examples send
  them. A check warns when an extension is set on a plan the API does not document it for.
- **Enforce.** `enforce = true` stops resources under the subscription overriding the plan with a
  resource level plan of their own; `false` allows it. Left out, the service keeps its value.

## Security contact

One contact per subscription, which ARM always names `default`. The defaults match what Microsoft
says Defender for Cloud does without one: subscription owners are emailed about high severity alerts
and attack paths. `alert_minimal_severity` and `attack_path_minimal_risk_level` take `Off` to stop
that kind of email, and an empty `notification_roles` stops role based emails. Microsoft limits the
volume, for example to four emails a day per address for high severity alerts.

The role and attack path options need the `2023-12-01-preview` API. There is no stable version of
Microsoft.Security/securityContacts.

## Integration settings, workspace and vulnerability assessment

- **`settings`** switches the integrations on or off: `MCAS` (Defender for Cloud Apps), `WDATP`
  (Defender for Endpoint), `WDATP_EXCLUDE_LINUX_PUBLIC_PREVIEW`, `WDATP_UNIFIED_SOLUTION` and
  `Sentinel`, with the meanings Microsoft gives them. The module sends Sentinel as an alert sync
  setting and the rest as data export settings, as the API requires.
- **`workspace_id`** points the subscription's workspace setting at a Log Analytics workspace. The
  API describes this as where the Log Analytics agent stores security data, and Microsoft retired
  that agent in 2024, so set it only if something in your estate still relies on it.
- **`server_vulnerability_assessment_provider`** takes `MdeTvm` (Microsoft Defender Vulnerability
  Management), the only value the API accepts.

## When Terraform stops managing something

ARM has no DELETE for a subscription's plans or integration settings: they always exist. The
pricings API says its DELETE is "valid only for resource scope". So the module updates them in
place with `azapi_update_resource`, which does nothing when it is destroyed, and pairs each one with
a destroy-time `azapi_resource_action`:

- **Plans** are put back to `Free` when an entry is removed, a plan is excluded, a subscription
  leaves `subscription_ids`, or the module is destroyed. That stops billing, and it is also what the
  azurerm provider does when a plan resource is deleted. Microsoft notes that turning Defender for
  Servers off can start automatic offboarding of eligible servers.
- **Settings** are put back to `enabled = false`, which is what azurerm does too.
- Plan changes in one subscription run one at a time: the pricings API takes one update per
  subscription at a time, and the azurerm provider serialises them for the same reason.
- With `reset_on_destroy = { plans = false }` (or `settings = false`), the destroy-time action only
  reads the resource, so it is left exactly as it was. azapi changes the action's method and body in
  place without calling Azure, so switching the reset off never triggers it. Make that change in an
  apply of its own, before removing anything: an entry removed in the same apply still resets.

The rest can be deleted, so destroying them deletes them:

- The **security contact**. Microsoft does not document what a subscription falls back to.
- The **workspace setting**. The API says new machines then report to the default workspace.
- The **server vulnerability assessment setting**. Microsoft does not document the effect.

## Before you apply

- **Permissions.** Microsoft's permissions table gives Security Admin, Contributor or Owner on the
  subscription the right to turn plans on and off and to configure email notifications, and says
  Owner is needed "to enable all capabilities of a plan" (extensions that assign roles, for
  example). The libre-devops azurerm module documents Owner as required for the integration
  settings, the workspace setting and the vulnerability assessment provider; Microsoft's table does
  not list those. An identity with Owner on every subscription in the list covers all of it.
- **One provider for every subscription.** azapi needs no provider block per subscription: each
  resource names its subscription in `parent_id`, and the identity only needs the roles above there.
- **The Microsoft.Security resource provider** must be registered, which it normally is on every
  subscription. The module does not check.

## API versions

Every api-version is a variable, so a root module can move one without a module release.

| Variable | Default | Used for |
|---|---|---|
| `pricing_api_version` | `2026-07-01` | Subscription plans and their reset |
| `setting_api_version` | `2022-05-01` | Integration settings and their reset |
| `security_contact_api_version` | `2023-12-01-preview` | The security contact |
| `workspace_setting_api_version` | `2017-08-01-preview` | The workspace setting (see below) |
| `server_vulnerability_assessment_api_version` | `2023-05-01` | The vulnerability assessment setting |

azapi validates an `azapi_resource`'s type and body at plan against a schema embedded in the
provider, which only knows the api-versions its release shipped with. The defaults are all known to
azapi 2.14. For a newer version, upgrade azapi or set `schema_validation_enabled = false`, and ARM
validates the body instead. ARM lists `2019-01-01` for workspace settings as well, but
azure-rest-api-specs defines only `2017-08-01-preview` and azapi 2.14 refuses `2019-01-01`, so the
older version stays the default. `azapi_update_resource` (plans and settings) is not validated by azapi;
the module's own checks on plan names, tiers and sub-plans cover those. The module needs azapi
2.9.0 or later: that release added the partial list handling the extensions rely on, and made an
action's api-version changeable without recreating it, so bumping `pricing_api_version` never fires
a reset.

## What the module enforces

At plan: subscription id format and no duplicates, plan names, tiers, `sub_plan` and extensions only
on `Standard`, `P1` or `P2` for VirtualMachines, override keys that are in `subscription_ids`, contact
addresses, roles, severities and risk levels, setting names, workspace ids, `MdeTvm`, and
api-version shapes. Checks warn about a deprecated plan turned on, an extension not documented for
its plan, Plan 2 extensions on Plan 1, and a contact that notifies nobody or about nothing.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `defender_security_contact_enabled` | `azapi_resource` | Set `isEnabled` to true, so that Defender for Cloud sends its emails to the security contact. |
| `defender_security_contact_has_recipients` | `azapi_resource` | Give emails, or set state to On in `notificationsByRole` and list the roles (`notification_roles` in the Libre DevOps module), so that somebody is told about alerts. |
| `defender_security_contact_gets_alerts` | `azapi_resource` | Add a source with `sourceType` Alert to `notificationsSources` (`alert_minimal_severity` other than Off in the Libre DevOps module), so that alerts are emailed. Ignore this if alerts reach your team another way, such as Microsoft Sentinel. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module, and **[uv](https://docs.astral.sh/uv/)** for `just schema-coverage`. Run `just` to
list recipes. The ones that need no cloud access:

- `just validate`: format check, validate, tflint and Trivy over the module and both examples.
- `just test`: the Terraform tests, against a mocked azapi provider.
- `just schema-coverage`: every azapi argument is set or excluded with a reason in
  `.schema-coverage.yaml`.
- `just docs`: regenerate this README from `HEADER.md`.

`just plan`, `just apply`, `just destroy` and `just e2e` mirror the `libre-devops/terraform-azure`
action against the remote state; the two that apply need `DEFENDER_ACCEPT_BILLING=yes` (see Cost).
Releasing is `just increment-release [patch|minor|major]`, and the Terraform Registry picks up the
tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_azapi"></a> [azapi](#requirement\_azapi) | >= 2.9.0, < 3.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azapi"></a> [azapi](#provider\_azapi) | >= 2.9.0, < 3.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azapi_resource.security_contact](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource.server_vulnerability_assessment](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource.workspace_setting](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource_action.plan_reset](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource_action) | resource |
| [azapi_resource_action.setting_reset](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource_action) | resource |
| [azapi_update_resource.plan](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/update_resource) | resource |
| [azapi_update_resource.setting](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/update_resource) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_plans"></a> [plans](#input\_plans) | Defender plans for every subscription in subscription\_ids, keyed by plan name (the pricing name ARM<br/>uses): AI, Api, AppServices, Arm, CloudPosture, ContainerRegistry, Containers, CosmosDbs, Dns,<br/>KeyVaults, KubernetesService, OpenSourceRelationalDatabases, SqlServers, SqlServerVirtualMachines,<br/>StorageAccounts or VirtualMachines. ContainerRegistry and KubernetesService are deprecated in favour<br/>of Containers, and Dns in favour of VirtualMachines.<br/><br/>Every Standard plan is billed. See the README's Cost section.<br/><br/>- tier: Free or Standard. Required, so turning a plan on is always an explicit choice.<br/>- sub\_plan: for a Standard plan with more than one sub-plan, for example P1 or P2 for<br/>  VirtualMachines, or DefenderForStorageV2 for StorageAccounts. Left out, the service applies the<br/>  full plan.<br/>- enforce: true stops resources under the subscription overriding the plan; false allows it. Left<br/>  out, the service keeps its current value.<br/>- extensions: plan extensions keyed by name (for example AgentlessVmScanning or<br/>  OnUploadMalwareScanning), each with enabled and optional additional\_properties (string values,<br/>  for example CapGBPerMonthPerStorageAccount = "5000"). Only the extensions listed are managed: the<br/>  service adds others itself, and those are left alone. To turn an extension off, set<br/>  enabled = false; removing it from the map stops managing it and leaves it as it was.<br/><br/>Removing a plan from this map, or excluding it for a subscription, resets it to Free when<br/>reset\_on\_destroy.plans is true (the default). | <pre>map(object({<br/>    tier     = string<br/>    sub_plan = optional(string)<br/>    enforce  = optional(bool)<br/>    extensions = optional(map(object({<br/>      enabled               = bool<br/>      additional_properties = optional(map(string), {})<br/>    })), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_pricing_api_version"></a> [pricing\_api\_version](#input\_pricing\_api\_version) | API version for Microsoft.Security/pricings, used for the subscription plans and for their reset to Free on destroy. 2026-07-01 is the newest stable version. | `string` | `"2026-07-01"` | no |
| <a name="input_reset_on_destroy"></a> [reset\_on\_destroy](#input\_reset\_on\_destroy) | What happens when Terraform stops managing a subscription plan or setting (its entry is removed,<br/>the subscription leaves subscription\_ids, a plan is excluded, or the module is destroyed). ARM has<br/>no DELETE for either at subscription scope, so the module resets them with a PUT instead.<br/><br/>- plans: true (default) puts the plan back to Free, which stops billing and matches what the azurerm<br/>  module does on delete. Turning off Defender for Servers can start automatic offboarding of eligible<br/>  servers. false leaves the plan exactly as it was.<br/>- settings: true (default) puts the integration setting back to enabled = false. false leaves it.<br/><br/>Security contacts, workspace settings and server vulnerability assessment settings can be deleted,<br/>so they are deleted. | <pre>object({<br/>    plans    = optional(bool, true)<br/>    settings = optional(bool, true)<br/>  })</pre> | `{}` | no |
| <a name="input_retry_error_message_regex"></a> [retry\_error\_message\_regex](#input\_retry\_error\_message\_regex) | Error messages that make azapi retry a request, as regular expressions: throttling and an operation already running on the same scope by default. Set null to turn retries off. | `list(string)` | <pre>[<br/>  "(?i)too many requests",<br/>  "(?i)AnotherOperationInProgress",<br/>  "(?i)another operation is in progress"<br/>]</pre> | no |
| <a name="input_schema_validation_enabled"></a> [schema\_validation\_enabled](#input\_schema\_validation\_enabled) | Whether azapi validates the type and body of the security contact, workspace setting and server vulnerability assessment setting against the schema embedded in the provider. That schema only knows the api-versions its azapi release shipped with, so an api-version newer than your azapi needs this set to false (or a newer azapi). Subscription plans and integration settings are azapi\_update\_resource, which azapi does not validate. | `bool` | `true` | no |
| <a name="input_security_contact"></a> [security\_contact](#input\_security\_contact) | The "default" security contact for every subscription in subscription\_ids: who Defender for Cloud<br/>emails about alerts and attack paths. null (default) leaves contacts alone. The defaults match<br/>Microsoft's own default (subscription owners, for high severity alerts and attack paths).<br/><br/>- emails: addresses to notify.<br/>- phone: a phone number for the contact.<br/>- enabled: whether the contact is enabled.<br/>- notification\_roles: notify everyone holding these roles on the subscription: AccountAdmin,<br/>  ServiceAdmin, Owner or Contributor. An empty list turns role notifications off.<br/>- alert\_minimal\_severity: email about alerts of this severity or higher: Low, Medium or High.<br/>  Off sends no alert emails.<br/>- attack\_path\_minimal\_risk\_level: email about attack paths of this risk level or higher: Low,<br/>  Medium, High or Critical. Off sends no attack path emails.<br/><br/>The azurerm provider cannot set roles or attack path notifications. | <pre>object({<br/>    emails                         = optional(list(string), [])<br/>    phone                          = optional(string)<br/>    enabled                        = optional(bool, true)<br/>    notification_roles             = optional(list(string), ["Owner"])<br/>    alert_minimal_severity         = optional(string, "High")<br/>    attack_path_minimal_risk_level = optional(string, "High")<br/>  })</pre> | `null` | no |
| <a name="input_security_contact_api_version"></a> [security\_contact\_api\_version](#input\_security\_contact\_api\_version) | API version for Microsoft.Security/securityContacts. 2023-12-01-preview is the newest, and the first with attack path notifications; there is no stable version that has them. | `string` | `"2023-12-01-preview"` | no |
| <a name="input_server_vulnerability_assessment_api_version"></a> [server\_vulnerability\_assessment\_api\_version](#input\_server\_vulnerability\_assessment\_api\_version) | API version for Microsoft.Security/serverVulnerabilityAssessmentsSettings. | `string` | `"2023-05-01"` | no |
| <a name="input_server_vulnerability_assessment_provider"></a> [server\_vulnerability\_assessment\_provider](#input\_server\_vulnerability\_assessment\_provider) | The vulnerability assessment provider for Azure servers in every subscription in subscription\_ids. MdeTvm (Microsoft Defender Vulnerability Management) is the only value the API accepts. null (default) leaves the setting alone. | `string` | `null` | no |
| <a name="input_setting_api_version"></a> [setting\_api\_version](#input\_setting\_api\_version) | API version for Microsoft.Security/settings (the integration settings). | `string` | `"2022-05-01"` | no |
| <a name="input_settings"></a> [settings](#input\_settings) | Integration settings for every subscription in subscription\_ids, keyed by setting name, each true<br/>(enabled) or false. Names and meanings as Microsoft defines them:<br/><br/>- MCAS: integration with Microsoft Defender for Cloud Apps.<br/>- WDATP: integration with Microsoft Defender for Endpoint.<br/>- WDATP\_EXCLUDE\_LINUX\_PUBLIC\_PREVIEW: the Defender for Endpoint integration that excludes the Linux<br/>  public preview.<br/>- WDATP\_UNIFIED\_SOLUTION: integration with the Defender for Endpoint unified agent solution.<br/>- Sentinel: integration with Microsoft Sentinel (alert sync).<br/><br/>Removing a setting puts it back to false when reset\_on\_destroy.settings is true (the default). | `map(bool)` | `{}` | no |
| <a name="input_subscription_ids"></a> [subscription\_ids](#input\_subscription\_ids) | The subscriptions the baseline (plans, security\_contact, settings, workspace\_id and server\_vulnerability\_assessment\_provider) applies to, as subscription resource ids (/subscriptions/<guid>, as data.azurerm\_subscription returns) or bare GUIDs. | `list(string)` | `[]` | no |
| <a name="input_subscription_overrides"></a> [subscription\_overrides](#input\_subscription\_overrides) | Per-subscription changes to the baseline, keyed by a subscription in subscription\_ids (in the same<br/>form, /subscriptions/<guid> or a bare GUID). Every attribute is optional, and left out it means<br/>"use the baseline".<br/><br/>- plans: plan entries that replace the baseline entry of the same name for this subscription<br/>  (whole entries, not single attributes), or add a plan the baseline does not have.<br/>- excluded\_plans: baseline plans this subscription does not get. An excluded plan that was managed<br/>  before is reset as reset\_on\_destroy.plans says.<br/>- security\_contact: replaces the baseline security\_contact for this subscription.<br/>- settings: merged over the baseline settings, so one setting can differ.<br/>- workspace\_id: replaces the baseline workspace\_id.<br/>- server\_vulnerability\_assessment\_provider: replaces the baseline provider.<br/><br/>For anything an override cannot express, such as leaving one concern unmanaged in one subscription,<br/>call the module a second time for those subscriptions. | <pre>map(object({<br/>    plans = optional(map(object({<br/>      tier     = string<br/>      sub_plan = optional(string)<br/>      enforce  = optional(bool)<br/>      extensions = optional(map(object({<br/>        enabled               = bool<br/>        additional_properties = optional(map(string), {})<br/>      })), {})<br/>    })), {})<br/>    excluded_plans = optional(set(string), [])<br/>    security_contact = optional(object({<br/>      emails                         = optional(list(string), [])<br/>      phone                          = optional(string)<br/>      enabled                        = optional(bool, true)<br/>      notification_roles             = optional(list(string), ["Owner"])<br/>      alert_minimal_severity         = optional(string, "High")<br/>      attack_path_minimal_risk_level = optional(string, "High")<br/>    }))<br/>    settings                                 = optional(map(bool), {})<br/>    workspace_id                             = optional(string)<br/>    server_vulnerability_assessment_provider = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Timeouts for every azapi resource the module manages. Unset keys keep azapi's defaults. | <pre>object({<br/>    create = optional(string)<br/>    read   = optional(string)<br/>    update = optional(string)<br/>    delete = optional(string)<br/>  })</pre> | `{}` | no |
| <a name="input_workspace_id"></a> [workspace\_id](#input\_workspace\_id) | The Log Analytics workspace that Defender for Cloud's workspace setting points every subscription in subscription\_ids at (a custom workspace instead of the default one). The API describes it as where the Log Analytics agent stores security data, and Microsoft retired that agent in 2024, so set it only if something in your estate still relies on it. null (default) leaves the setting alone. | `string` | `null` | no |
| <a name="input_workspace_setting_api_version"></a> [workspace\_setting\_api\_version](#input\_workspace\_setting\_api\_version) | API version for Microsoft.Security/workspaceSettings. ARM also lists 2019-01-01, but azure-rest-api-specs defines only 2017-08-01-preview and azapi 2.14's embedded schema refuses 2019-01-01, so 2017-08-01-preview stays the default. To try 2019-01-01, set it here with schema\_validation\_enabled = false. | `string` | `"2017-08-01-preview"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_plans"></a> [plans](#output\_plans) | Every subscription plan the module manages, keyed "<subscription guid>/<plan>": the subscription id, plan name, tier, sub-plan and enforce setting as configured, and what ARM last reported (pricing\_tier, sub\_plan, free\_trial\_remaining\_time, resources\_coverage\_status, deprecated and replaced\_by). |
| <a name="output_security_contact_ids"></a> [security\_contact\_ids](#output\_security\_contact\_ids) | Map of subscription guid to the id of its default security contact. |
| <a name="output_server_vulnerability_assessment_setting_ids"></a> [server\_vulnerability\_assessment\_setting\_ids](#output\_server\_vulnerability\_assessment\_setting\_ids) | Map of subscription guid to the id of its server vulnerability assessment setting. |
| <a name="output_setting_ids"></a> [setting\_ids](#output\_setting\_ids) | Map of "<subscription guid>/<setting>" to the id of the integration setting. |
| <a name="output_standard_plans"></a> [standard\_plans](#output\_standard\_plans) | Map of subscription guid to the sorted list of plans the module sets to Standard there: the billable set, worth reviewing in a pull request. |
| <a name="output_subscription_ids"></a> [subscription\_ids](#output\_subscription\_ids) | The subscriptions the baseline applies to, as /subscriptions/<guid> ids with lower case GUIDs. |
| <a name="output_workspace_setting_ids"></a> [workspace\_setting\_ids](#output\_workspace\_setting\_ids) | Map of subscription guid to the id of its workspace setting. |
<!-- END_TF_DOCS -->
