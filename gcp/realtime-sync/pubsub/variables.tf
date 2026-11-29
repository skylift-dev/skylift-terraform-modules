variable "org_id" {
  description = "Numeric ID of the Google Cloud organization whose Workspace / Cloud Identity admin audit logs are forwarded to Skylift"
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.org_id))
    error_message = "The org_id must be a numeric organization ID (digits only), e.g. 123456789012."
  }
}

variable "project_id" {
  description = "ID of the project that hosts the Pub/Sub topic and subscriptions"
  type        = string
}

variable "skylift_push_endpoint" {
  description = "Skylift HTTPS ingest URL (POST /v1/events/gcpiam/{account_gid}). Also used as the OIDC token audience, so it must match exactly what Skylift shows on the account card"
  type        = string

  validation {
    condition     = startswith(var.skylift_push_endpoint, "https://")
    error_message = "The skylift_push_endpoint must start with https://."
  }
}

variable "push_service_account_email" {
  description = "Email of the service account Skylift already uses for this account. Pub/Sub signs the push OIDC token as this service account"
  type        = string

  validation {
    condition     = can(regex("^[^@[:space:]]+@[^@[:space:]]+\\.gserviceaccount\\.com$", var.push_service_account_email))
    error_message = "The push_service_account_email must be a service account email ending in .gserviceaccount.com."
  }
}

variable "name_prefix" {
  description = "Prefix for the names of all created resources"
  type        = string
  default     = "skylift-realtime"
}

variable "create_dead_letter" {
  description = "Create a dead-letter topic and pull subscription so undeliverable messages are retained and can be inspected"
  type        = bool
  default     = true
}

variable "labels" {
  description = "Labels to apply to the Pub/Sub topics and subscriptions"
  type        = map(string)
  default     = {}
}

variable "max_delivery_attempts" {
  description = "Number of failed push deliveries before a message is moved to the dead-letter topic (only used when create_dead_letter is true)"
  type        = number
  default     = 10

  validation {
    condition     = var.max_delivery_attempts >= 5 && var.max_delivery_attempts <= 100 && floor(var.max_delivery_attempts) == var.max_delivery_attempts
    error_message = "The max_delivery_attempts must be an integer between 5 and 100."
  }
}

variable "message_retention_duration" {
  description = "How long unacknowledged messages are retained by the subscriptions, as seconds with an s suffix (10 minutes to 7 days)"
  type        = string
  default     = "604800s"

  validation {
    condition     = can(regex("^[0-9]+s$", var.message_retention_duration)) && try(tonumber(trimsuffix(var.message_retention_duration, "s")) >= 600 && tonumber(trimsuffix(var.message_retention_duration, "s")) <= 604800, false)
    error_message = "The message_retention_duration must be between 600s and 604800s, e.g. \"604800s\"."
  }
}
