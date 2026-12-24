policytest {
  targets = ["azapi_defender_for_cloud_subscriptions.policy.hcl"]
}

locals {
  contact = "Microsoft.Security/securityContacts@2023-12-01-preview"
}

# What the module builds when only the required inputs are given.
resource "azapi_resource" "module_defaults" {
  attrs = {
    type = local.contact
    body = {
      properties = {
        emails              = ""
        isEnabled           = true
        notificationsByRole = { state = "On", roles = ["Owner"] }
        notificationsSources = [
          { sourceType = "Alert", minimalSeverity = "High" },
          { sourceType = "AttackPath", minimalRiskLevel = "High" },
        ]
      }
    }
  }
}

# An address is enough without any roles.
resource "azapi_resource" "emails_without_roles" {
  attrs = {
    type = local.contact
    body = {
      properties = {
        emails               = "soc@example.com"
        isEnabled            = true
        notificationsByRole  = { state = "Off", roles = [] }
        notificationsSources = [{ sourceType = "Alert", minimalSeverity = "Medium" }]
      }
    }
  }
}

resource "azapi_resource" "contact_disabled" {
  expect_failure = true
  attrs = {
    type = local.contact
    body = {
      properties = {
        emails               = "soc@example.com"
        isEnabled            = false
        notificationsByRole  = { state = "On", roles = ["Owner"] }
        notificationsSources = [{ sourceType = "Alert", minimalSeverity = "High" }]
      }
    }
  }
}

resource "azapi_resource" "contact_enabled_left_out" {
  expect_failure = true
  attrs = {
    type = local.contact
    body = {
      properties = {
        emails               = "soc@example.com"
        notificationsByRole  = { state = "On", roles = ["Owner"] }
        notificationsSources = [{ sourceType = "Alert", minimalSeverity = "High" }]
      }
    }
  }
}

resource "azapi_resource" "no_recipients" {
  expect_failure = true
  attrs = {
    type = local.contact
    body = {
      properties = {
        emails               = ""
        isEnabled            = true
        notificationsByRole  = { state = "On", roles = [] }
        notificationsSources = [{ sourceType = "Alert", minimalSeverity = "High" }]
      }
    }
  }
}

resource "azapi_resource" "roles_listed_but_off" {
  expect_failure = true
  attrs = {
    type = local.contact
    body = {
      properties = {
        isEnabled            = true
        notificationsByRole  = { state = "Off", roles = ["Owner"] }
        notificationsSources = [{ sourceType = "Alert", minimalSeverity = "High" }]
      }
    }
  }
}

resource "azapi_resource" "attack_paths_only" {
  expect_failure = true
  attrs = {
    type = local.contact
    body = {
      properties = {
        emails               = "soc@example.com"
        isEnabled            = true
        notificationsByRole  = { state = "On", roles = ["Owner"] }
        notificationsSources = [{ sourceType = "AttackPath", minimalRiskLevel = "High" }]
      }
    }
  }
}

resource "azapi_resource" "no_sources" {
  expect_failure = true
  attrs = {
    type = local.contact
    body = {
      properties = {
        emails              = "soc@example.com"
        isEnabled           = true
        notificationsByRole = { state = "On", roles = ["Owner"] }
      }
    }
  }
}

resource "azapi_resource" "sources_null" {
  expect_failure = true
  attrs = {
    type = local.contact
    body = {
      properties = {
        emails               = "soc@example.com"
        isEnabled            = true
        notificationsByRole  = { state = "On", roles = ["Owner"] }
        notificationsSources = null
      }
    }
  }
}

# Azure takes the type in any case, and so does the policy.
resource "azapi_resource" "type_in_lower_case" {
  expect_failure = true
  attrs = {
    type = "microsoft.security/securitycontacts@2023-12-01-preview"
    body = { properties = {} }
  }
}

# Older API versions have no isEnabled or notificationsSources, and are not checked.
resource "azapi_resource" "api_version_2020" {
  attrs = {
    type = "Microsoft.Security/securityContacts@2020-01-01-preview"
    body = {
      properties = {
        emails              = "soc@example.com"
        notificationsByRole = { state = "On", roles = ["Owner"] }
        alertNotifications  = { state = "On", minimalSeverity = "High" }
      }
    }
  }
}

resource "azapi_resource" "api_version_2017" {
  attrs = {
    type = "Microsoft.Security/securityContacts@2017-08-01-preview"
    body = { properties = { email = "soc@example.com", alertNotifications = "On", alertsToAdmins = "On" } }
  }
}

# Other azapi resources are left alone.
resource "azapi_resource" "something_else" {
  attrs = {
    type = "Microsoft.Security/workspaceSettings@2017-08-01-preview"
    body = { properties = { scope = "/subscriptions/00000000-0000-0000-0000-000000000000" } }
  }
}
