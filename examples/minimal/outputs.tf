output "security_contact_ids" {
  description = "Map of subscription guid to the id of its default security contact."
  value       = module.defender_for_cloud_subscriptions.security_contact_ids
}

output "subscription_ids" {
  description = "The subscriptions the baseline applies to."
  value       = module.defender_for_cloud_subscriptions.subscription_ids
}
