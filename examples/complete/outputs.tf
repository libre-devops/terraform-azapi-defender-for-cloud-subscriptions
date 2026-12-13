output "plans" {
  description = "Every subscription plan the module manages, with what ARM last reported."
  value       = module.defender_for_cloud_subscriptions.plans
}

output "security_contact_ids" {
  description = "Map of subscription guid to the id of its default security contact."
  value       = module.defender_for_cloud_subscriptions.security_contact_ids
}

output "standard_plans" {
  description = "Map of subscription guid to the plans set to Standard there: the billable set."
  value       = module.defender_for_cloud_subscriptions.standard_plans
}

output "workspace_setting_ids" {
  description = "Map of subscription guid to the id of its workspace setting."
  value       = module.defender_for_cloud_subscriptions.workspace_setting_ids
}
