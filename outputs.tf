output "plans" {
  description = "Every subscription plan the module manages, keyed \"<subscription guid>/<plan>\": the subscription id, plan name, tier, sub-plan and enforce setting as configured, and what ARM last reported (pricing_tier, sub_plan, free_trial_remaining_time, resources_coverage_status, deprecated and replaced_by)."
  value = {
    for k, p in local.plans : k => {
      subscription_id = p.subscription_id
      name            = p.name
      tier            = p.tier
      sub_plan        = p.sub_plan
      enforce         = p.enforce
      reported        = try(azapi_update_resource.plan[k].output, null)
    }
  }
}

output "security_contact_ids" {
  description = "Map of subscription guid to the id of its default security contact."
  value       = { for k, v in azapi_resource.security_contact : k => v.id }
}

output "server_vulnerability_assessment_setting_ids" {
  description = "Map of subscription guid to the id of its server vulnerability assessment setting."
  value       = { for k, v in azapi_resource.server_vulnerability_assessment : k => v.id }
}

output "setting_ids" {
  description = "Map of \"<subscription guid>/<setting>\" to the id of the integration setting."
  value       = { for k, v in azapi_update_resource.setting : k => v.id }
}

output "standard_plans" {
  description = "Map of subscription guid to the sorted list of plans the module sets to Standard there: the billable set, worth reviewing in a pull request."
  value = {
    for sub in local.subscriptions : sub => sort([for k, p in local.plans : p.name if p.tier == "Standard" && p.subscription_id == "/subscriptions/${sub}"])
  }
}

output "subscription_ids" {
  description = "The subscriptions the baseline applies to, as /subscriptions/<guid> ids with lower case GUIDs."
  value       = [for sub in local.subscriptions : "/subscriptions/${sub}"]
}

output "workspace_setting_ids" {
  description = "Map of subscription guid to the id of its workspace setting."
  value       = { for k, v in azapi_resource.workspace_setting : k => v.id }
}
