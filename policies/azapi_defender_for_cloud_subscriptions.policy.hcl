# Who Defender for Cloud emails, and about what. In an HCP Terraform or Terraform Enterprise policy set they check
# every Microsoft.Security/securityContacts written with azapi_resource, whichever module or resource block it
# comes from. API versions before 2023-12-01-preview shape a contact differently and are not checked.
policy {
  required_providers {
    azapi = {
      source  = "Azure/azapi"
      version = ">= 2.9.0, < 3.0.0"
    }
  }
}

resource_policy "azapi_resource" "defender_security_contact_enabled" {
  enforcement_level = "advisory"

  # Azure compares resource types without case.
  filter = core::startswith(local.type, "microsoft.security/securitycontacts@") && !core::startswith(local.type, "microsoft.security/securitycontacts@2017") && !core::startswith(local.type, "microsoft.security/securitycontacts@2020")

  locals {
    type = core::lower(attrs.type)
  }

  enforce {
    condition     = core::try(attrs.body.properties.isEnabled, null) == true
    error_message = "Set isEnabled to true, so that Defender for Cloud sends its emails to the security contact."
  }
}

resource_policy "azapi_resource" "defender_security_contact_has_recipients" {
  enforcement_level = "advisory"

  filter = core::startswith(local.type, "microsoft.security/securitycontacts@") && !core::startswith(local.type, "microsoft.security/securitycontacts@2017") && !core::startswith(local.type, "microsoft.security/securitycontacts@2020")

  locals {
    type         = core::lower(attrs.type)
    emails       = core::try(attrs.body.properties.emails, null)
    has_emails   = local.emails != null && local.emails != ""
    roles_are_on = core::try(attrs.body.properties.notificationsByRole.state, null) == "On"
    has_roles    = core::try(core::length(attrs.body.properties.notificationsByRole.roles), 0) > 0
  }

  enforce {
    condition     = core::anytrue([local.has_emails, core::alltrue([local.roles_are_on, local.has_roles])])
    error_message = "Give emails, or set state to On in notificationsByRole and list the roles (notification_roles in the Libre DevOps module), so that somebody is told about alerts."
  }
}

resource_policy "azapi_resource" "defender_security_contact_gets_alerts" {
  enforcement_level = "advisory"

  filter = core::startswith(local.type, "microsoft.security/securitycontacts@") && !core::startswith(local.type, "microsoft.security/securitycontacts@2017") && !core::startswith(local.type, "microsoft.security/securitycontacts@2020")

  locals {
    type    = core::lower(attrs.type)
    sources = core::try(attrs.body.properties.notificationsSources[*].sourceType, [])
  }

  enforce {
    condition     = core::contains(local.sources, "Alert")
    error_message = "Add a source with sourceType Alert to notificationsSources (alert_minimal_severity other than Off in the Libre DevOps module), so that alerts are emailed. Ignore this if alerts reach your team another way, such as Microsoft Sentinel."
  }
}
