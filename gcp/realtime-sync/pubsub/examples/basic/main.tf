provider "google" {
  project = var.project_id
}

variable "org_id" {
  description = "Numeric Google Cloud organization ID"
  type        = string
  default     = "123456789012"
}

variable "project_id" {
  description = "Project that hosts the Pub/Sub topic and subscription"
  type        = string
  default     = "my-skylift-project"
}

variable "skylift_push_endpoint" {
  description = "Ingest URL from the Skylift account card (Real-time sync)"
  type        = string
  default     = "https://ingest.example.com/v1/events/gcpiam/00000000-0000-0000-0000-000000000000"
}

variable "push_service_account_email" {
  description = "Service account already configured for the Skylift account"
  type        = string
  default     = "skylift@my-skylift-project.iam.gserviceaccount.com"
}

module "skylift_realtime_sync" {
  source = "../../"

  org_id                     = var.org_id
  project_id                 = var.project_id
  skylift_push_endpoint      = var.skylift_push_endpoint
  push_service_account_email = var.push_service_account_email

  labels = {
    managed-by = "terraform"
  }
}

output "subscription_id" {
  value = module.skylift_realtime_sync.subscription_id
}

output "log_filter" {
  value = module.skylift_realtime_sync.log_filter
}
