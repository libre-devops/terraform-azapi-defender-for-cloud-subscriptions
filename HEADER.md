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
