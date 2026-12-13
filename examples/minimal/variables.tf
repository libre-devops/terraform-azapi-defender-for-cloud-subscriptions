variable "security_contact_emails" {
  description = "Addresses Defender for Cloud emails about alerts and attack paths. The default is a documentation address (RFC 2606): replace it."
  type        = list(string)
  default     = ["soc@example.com"]
}
