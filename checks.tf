# check blocks warn after plan and apply without blocking. These catch configurations ARM accepts
# that then do less than they appear to.

# ContainerRegistry and KubernetesService were replaced by Containers, and Dns by VirtualMachines.
check "no_deprecated_plans_turned_on" {
  assert {
    condition = alltrue([
      for p in values(local.plans) : !(p.tier == "Standard" && contains(["ContainerRegistry", "KubernetesService", "Dns"], p.name))
    ])
    error_message = "A deprecated Defender plan is set to Standard: ${join(", ", sort(distinct([for p in values(local.plans) : p.name if p.tier == "Standard" && contains(["ContainerRegistry", "KubernetesService", "Dns"], p.name)])))}. ContainerRegistry and KubernetesService are replaced by Containers, and Dns by VirtualMachines."
  }
}

# The API documents which plans each extension belongs to. An extension on another plan, or one the
# API does not document, may be refused or ignored.
check "extensions_are_documented_for_their_plan" {
  assert {
    condition = alltrue(flatten([
      for p in values(local.plans) : [
        for en in keys(p.extensions) : contains(lookup(local.documented_extensions, en, []), p.name)
      ]
    ]))
    error_message = "These extensions are not documented for the plan they are set on (or not documented at all): ${join(", ", sort(distinct(flatten([for p in values(local.plans) : [for en in keys(p.extensions) : "${p.name}/${en}" if !contains(lookup(local.documented_extensions, en, []), p.name)]]))))}."
  }
}

# Agentless scanning and file integrity monitoring come with Defender for Servers Plan 2 only.
check "plan_2_extensions_on_plan_2" {
  assert {
    condition = alltrue(flatten([
      for p in values(local.plans) : [
        for en, e in p.extensions : !(p.name == "VirtualMachines" && p.sub_plan == "P1" && e.enabled && contains(["AgentlessVmScanning", "FileIntegrityMonitoring"], en))
      ]
    ]))
    error_message = "AgentlessVmScanning and FileIntegrityMonitoring are Defender for Servers Plan 2 features, but are enabled on a VirtualMachines plan with sub_plan = \"P1\"."
  }
}

# A contact with no addresses and no roles notifies nobody.
check "security_contacts_have_recipients" {
  assert {
    condition = alltrue([
      for c in values(local.security_contacts) : !c.enabled || length(c.emails) > 0 || length(c.notification_roles) > 0
    ])
    error_message = "An enabled security contact has no email addresses and no notification roles, so nobody is notified."
  }
}

# A contact with neither alert nor attack path notifications sends nothing.
check "security_contacts_have_sources" {
  assert {
    condition = alltrue([
      for c in values(local.security_contacts) : !c.enabled || c.alert_minimal_severity != "Off" || c.attack_path_minimal_risk_level != "Off"
    ])
    error_message = "An enabled security contact has alert_minimal_severity and attack_path_minimal_risk_level both Off, so no notifications are sent."
  }
}
