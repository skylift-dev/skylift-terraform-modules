# `skylift.dev` AWS Real-time Sync Module

This Terraform module forwards IAM group and group membership changes from CloudTrail, through EventBridge, to the `skylift.dev` HTTPS ingest endpoint so that IAM groups are synchronized in near real time.

## What it does

- Creates an EventBridge rule on the default bus matching these IAM CloudTrail events (`detail.eventName`):
  - `CreateGroup`, `UpdateGroup`, `DeleteGroup`
  - `AddUserToGroup`, `RemoveUserFromGroup`
  - `DeleteUser`
- Delivers matching events to `skylift.dev` through an EventBridge API destination (`POST`), authenticated with a per-account shared secret sent in the `X-Skylift-Signature` header.
- Retries failed deliveries and optionally parks undeliverable events in an SQS dead-letter queue.
- Optionally creates a multi-region CloudTrail trail (and S3 bucket) recording management events.

## Prerequisites

- **A CloudTrail trail recording management events must exist.** EventBridge only receives "AWS API Call via CloudTrail" events when a trail is recording them. If your account has none, set `create_trail = true`.
- **Everything lives in `us-east-1`.** IAM is a global service and its CloudTrail events reach EventBridge only in `us-east-1`, so the rule, API destination, role and queue are created there regardless of where your other resources are. The module therefore requires an aliased provider `aws.us_east_1`.
- **Skylift ingest URL and secret.** Both are shown on the Skylift account card under **Real-time sync**. The secret is shown once; it can be rotated on the same card, after which you update `skylift_webhook_secret` and re-apply.

## Usage

```hcl
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

module "skylift_realtime_sync" {
  source = "./aws/realtime-sync/eventbridge"

  providers = {
    aws.us_east_1 = aws.us_east_1
  }

  skylift_ingest_url     = "https://<your Skylift ingest URL>/v1/events/aws/<your account gid>"
  skylift_webhook_secret = var.skylift_webhook_secret

  create_trail = false

  tags = {
    Environment = "production"
    ManagedBy   = "terraform"
  }
}
```

See [`examples/basic`](./examples/basic) for a complete root module.

## Verify

After `terraform apply`, make any group change, for example:

```bash
aws iam update-group --group-name X --new-group-name X
```

CloudTrail events can take a few minutes to arrive. The account card in Skylift then shows **Active**.

## Dead-letter queue and retries

EventBridge retries failed deliveries to Skylift for up to 24 hours (`maximum_event_age_in_seconds = 86400`) and up to 185 attempts. With `create_dlq = true` (the default), events that still cannot be delivered are sent to an SQS queue (`dlq_url` / `dlq_arn` outputs), encrypted with SQS-managed SSE and retained for `dlq_message_retention_seconds` (14 days by default). Monitor this queue; messages in it indicate Skylift was unreachable or rejected the event (for example after a secret rotation that was not yet applied).

## Trail

With `create_trail = true` the module creates a multi-region trail recording management events (including global service events). If `trail_s3_bucket_name` is null it also creates an S3 bucket with public access blocked, server-side encryption and the standard CloudTrail bucket policy. If you pass an existing bucket, it must already allow CloudTrail to write to it.

## Removal

Run `terraform destroy` (or remove the module block and apply). Skylift stops receiving real-time events; the periodic sync continues to work. If the module created the trail and bucket, they are removed too; a non-empty trail bucket must be emptied first.

## Requirements

| Name | Version |
|------|---------|
| terraform | >= 1.3 |
| aws | >= 6.0 (configuration alias `aws.us_east_1`) |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| `skylift_ingest_url` | Skylift HTTPS ingest endpoint (must start with `https://`) | `string` | n/a | yes |
| `skylift_webhook_secret` | Shared secret for `X-Skylift-Signature` (sensitive, at least 32 characters) | `string` | n/a | yes |
| `name_prefix` | Prefix for all resource names | `string` | `"skylift-realtime"` | no |
| `create_dlq` | Create the SQS dead-letter queue | `bool` | `true` | no |
| `dlq_message_retention_seconds` | DLQ message retention (60 to 1209600) | `number` | `1209600` | no |
| `invocation_rate_limit_per_second` | Max invocations per second (1 to 300) | `number` | `10` | no |
| `create_trail` | Create a multi-region management-events trail | `bool` | `false` | no |
| `trail_s3_bucket_name` | Existing bucket for the trail; used only when `create_trail` is true, module creates one when null | `string` | `null` | no |
| `tags` | Tags applied to taggable resources | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| `rule_arn` | ARN of the EventBridge rule |
| `api_destination_arn` | ARN of the API destination |
| `connection_arn` | ARN of the EventBridge connection |
| `dlq_arn` | DLQ ARN, null when disabled |
| `dlq_url` | DLQ URL, null when disabled |
| `event_names` | IAM event names forwarded to Skylift |
| `trail_arn` | Trail ARN, null when not created |

## License

This module is provided as-is for use with skylift.dev infrastructure.
