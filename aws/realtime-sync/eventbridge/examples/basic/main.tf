provider "aws" {
  region = "eu-west-1"
}

# IAM events reach EventBridge only in us-east-1
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

variable "skylift_ingest_url" {
  description = "Ingest URL shown on the Skylift account card under Real-time sync"
  type        = string
  default     = "https://ingest.example.com/v1/events/aws/00000000-0000-0000-0000-000000000000"
}

variable "skylift_webhook_secret" {
  description = "Shared secret shown on the Skylift account card under Real-time sync"
  type        = string
  sensitive   = true
  default     = "replace-me-with-the-secret-from-skylift-0123456789"
}

module "skylift_realtime_sync" {
  source = "../../"

  providers = {
    aws.us_east_1 = aws.us_east_1
  }

  skylift_ingest_url     = var.skylift_ingest_url
  skylift_webhook_secret = var.skylift_webhook_secret

  # Set to true if the account has no CloudTrail trail recording management events
  create_trail = false

  tags = {
    ManagedBy = "terraform"
  }
}

output "rule_arn" {
  value = module.skylift_realtime_sync.rule_arn
}
