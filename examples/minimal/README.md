<!--
  Header for the minimal example README. Edit this file, then run `just docs`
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

# Minimal example

The security contact for the subscription the providers sign in to, with Microsoft's default
recipients (subscription owners) plus the addresses in `security_contact_emails`. No Defender plan
is touched, so nothing here is billable.

`just e2e minimal` applies then always destroys, and needs `DEFENDER_ACCEPT_BILLING=yes`. Destroying
it deletes the contact.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
# Minimal call: the security contact for the subscription the providers sign in to. No Defender plan
# is touched, so nothing here is billable.
data "azurerm_subscription" "current" {}

module "defender_for_cloud_subscriptions" {
  source = "../../"

  subscription_ids = [data.azurerm_subscription.current.id]

  security_contact = {
    emails = var.security_contact_emails
  }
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

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_subscription.current](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/data-sources/subscription) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_security_contact_emails"></a> [security\_contact\_emails](#input\_security\_contact\_emails) | Addresses Defender for Cloud emails about alerts and attack paths. The default is a documentation address (RFC 2606): replace it. | `list(string)` | <pre>[<br/>  "soc@example.com"<br/>]</pre> | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_security_contact_ids"></a> [security\_contact\_ids](#output\_security\_contact\_ids) | Map of subscription guid to the id of its default security contact. |
| <a name="output_subscription_ids"></a> [subscription\_ids](#output\_subscription\_ids) | The subscriptions the baseline applies to. |
<!-- END_TF_DOCS -->
