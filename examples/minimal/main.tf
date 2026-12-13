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
