variable "skylift_ingest_url" {
  description = "Skylift HTTPS ingest endpoint for this AWS account (POST /v1/events/aws/{account_gid}), shown on the Skylift account card under Real-time sync"
  type        = string

  validation {
    condition     = startswith(var.skylift_ingest_url, "https://")
    error_message = "The skylift_ingest_url must start with https://"
  }
}

variable "skylift_webhook_secret" {
  description = "Per-account shared secret sent in the X-Skylift-Signature header, shown once on the Skylift account card under Real-time sync"
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.skylift_webhook_secret) >= 32
    error_message = "The skylift_webhook_secret must be at least 32 characters"
  }
}

variable "name_prefix" {
  description = "Prefix used to name all resources created by this module"
  type        = string
  default     = "skylift-realtime"
}

variable "create_dlq" {
  description = "Create an SQS dead-letter queue for events that could not be delivered to Skylift"
  type        = bool
  default     = true
}

variable "dlq_message_retention_seconds" {
  description = "How long messages are kept in the dead-letter queue (60 to 1209600 seconds)"
  type        = number
  default     = 1209600

  validation {
    condition     = var.dlq_message_retention_seconds >= 60 && var.dlq_message_retention_seconds <= 1209600
    error_message = "The dlq_message_retention_seconds must be between 60 and 1209600"
  }
}

variable "invocation_rate_limit_per_second" {
  description = "Maximum number of invocations per second EventBridge sends to the Skylift endpoint"
  type        = number
  default     = 10

  validation {
    condition     = var.invocation_rate_limit_per_second >= 1 && var.invocation_rate_limit_per_second <= 300
    error_message = "The invocation_rate_limit_per_second must be between 1 and 300"
  }
}

variable "create_trail" {
  description = "Create a multi-region CloudTrail trail recording management events. Set to false if your account already has one"
  type        = bool
  default     = false
}

variable "trail_s3_bucket_name" {
  description = "Existing S3 bucket for the trail (it must already allow CloudTrail to write). Only used when create_trail is true; when null the module creates a bucket"
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags to apply to all taggable resources"
  type        = map(string)
  default     = {}
}
