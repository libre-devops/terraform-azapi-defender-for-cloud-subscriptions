variable "additional_subscription_ids" {
  description = "Further subscriptions the baseline applies to, as /subscriptions/<guid> ids, alongside the one the providers sign in to."
  type        = list(string)
  default     = []
}

variable "deployed_branch" {
  description = "The branch the deployment ran from, for the tags module."
  type        = string
  default     = "main"
}

variable "deployed_repo" {
  description = "The repository the deployment ran from, for the tags module."
  type        = string
  default     = "libre-devops/terraform-azapi-defender-for-cloud-subscriptions"
}

variable "loc" {
  description = "Outfix: short Azure region code used in resource names (for example uks)."
  type        = string
  default     = "uks"
}

variable "regions" {
  description = "Map of short region codes to Azure region slugs."
  type        = map(string)
  default = {
    uks = "uksouth"
    ukw = "ukwest"
    eus = "eastus"
    euw = "westeurope"
  }
}

variable "security_contact_emails" {
  description = "Addresses Defender for Cloud emails about alerts and attack paths. The default is a documentation address (RFC 2606): replace it."
  type        = list(string)
  default     = ["soc@example.com"]
}

variable "servers_plan_1_subscription_ids" {
  description = "Subscriptions, from those the baseline applies to, that take Defender for Servers Plan 1 instead of Plan 2."
  type        = list(string)
  default     = []
}

variable "short" {
  description = "Infix: short product code used in resource names."
  type        = string
  default     = "ldo"
}
