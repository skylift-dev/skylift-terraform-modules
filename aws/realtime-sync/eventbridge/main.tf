/**
* # `skylift.dev` AWS Real-time Sync Module
*
* This Terraform module forwards IAM group and group membership changes from CloudTrail, through EventBridge, to the `skylift.dev` HTTPS ingest endpoint so that IAM groups are synchronized in near real time.
*
* ## Features
*
* - Creates an EventBridge rule on the default bus matching these IAM CloudTrail events:
*   - `CreateGroup`, `UpdateGroup`, `DeleteGroup`
*   - `AddUserToGroup`, `RemoveUserFromGroup`
*   - `DeleteUser`
* - Delivers matching events to `skylift.dev` through an EventBridge API destination, authenticated with a per-account shared secret in the `X-Skylift-Signature` header.
* - Retries failed deliveries for up to 24 hours and optionally parks undeliverable events in an SQS dead-letter queue.
* - Optionally creates a multi-region CloudTrail trail (and S3 bucket) recording management events.
* - IAM is a global service whose events reach EventBridge only in `us-east-1`, so all resources are created through the `aws.us_east_1` provider alias.
*
* ## Usage
*
* ```hcl
* provider "aws" {
*   region = "eu-west-1"
* }
*
* provider "aws" {
*   alias  = "us_east_1"
*   region = "us-east-1"
* }
*
* module "skylift_realtime_sync" {
*   source = "./aws/realtime-sync/eventbridge"
*
*   providers = {
*     aws.us_east_1 = aws.us_east_1
*   }
*
*   # Both values are shown on the Skylift account card under Real-time sync
*   skylift_ingest_url     = "https://<your Skylift ingest URL>/v1/events/aws/<your account gid>"
*   skylift_webhook_secret = var.skylift_webhook_secret
*
*   # Set to true if the account has no CloudTrail trail recording management events
*   create_trail = false
*
*   tags = {
*     Environment = "production"
*     ManagedBy   = "terraform"
*   }
* }
* ```
*
* ## License
*
* This module is provided as-is for use with skylift.dev infrastructure.
*
*/

locals {
  # Must match the event names accepted by the Skylift AWS adapter exactly.
  skylift_event_names = [
    "CreateGroup",
    "UpdateGroup",
    "DeleteGroup",
    "AddUserToGroup",
    "RemoveUserFromGroup",
    "DeleteUser",
  ]

  create_trail_bucket = var.create_trail && var.trail_s3_bucket_name == null
  trail_name          = "${var.name_prefix}-trail"
  trail_bucket_name   = local.create_trail_bucket ? "${var.name_prefix}-trail-${data.aws_caller_identity.current.account_id}" : var.trail_s3_bucket_name
  trail_arn           = "arn:${data.aws_partition.current.partition}:cloudtrail:us-east-1:${data.aws_caller_identity.current.account_id}:trail/${local.trail_name}"
}

data "aws_caller_identity" "current" {
  provider = aws.us_east_1
}

data "aws_partition" "current" {
  provider = aws.us_east_1
}

# Connection carrying the shared secret as the X-Skylift-Signature header
resource "aws_cloudwatch_event_connection" "this" {
  provider = aws.us_east_1

  name               = var.name_prefix
  description        = "Authenticates deliveries to skylift.dev"
  authorization_type = "API_KEY"

  auth_parameters {
    api_key {
      key   = "X-Skylift-Signature"
      value = var.skylift_webhook_secret
    }
  }
}

resource "aws_cloudwatch_event_api_destination" "this" {
  provider = aws.us_east_1

  name                             = var.name_prefix
  description                      = "skylift.dev ingest endpoint"
  connection_arn                   = aws_cloudwatch_event_connection.this.arn
  invocation_endpoint              = var.skylift_ingest_url
  http_method                      = "POST"
  invocation_rate_limit_per_second = var.invocation_rate_limit_per_second
}

resource "aws_cloudwatch_event_rule" "this" {
  provider = aws.us_east_1

  name        = var.name_prefix
  description = "Forwards IAM group and membership changes to skylift.dev"

  event_pattern = jsonencode({
    source      = ["aws.iam"]
    detail-type = ["AWS API Call via CloudTrail"]
    detail = {
      eventSource = ["iam.amazonaws.com"]
      eventName   = local.skylift_event_names
    }
  })

  tags = var.tags
}

# Role EventBridge assumes to call the API destination
data "aws_iam_policy_document" "events_assume_role" {
  provider = aws.us_east_1

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

data "aws_iam_policy_document" "invoke_api_destination" {
  provider = aws.us_east_1

  statement {
    effect    = "Allow"
    actions   = ["events:InvokeApiDestination"]
    resources = [aws_cloudwatch_event_api_destination.this.arn]
  }
}

resource "aws_iam_role" "invoke" {
  provider = aws.us_east_1

  name               = "${var.name_prefix}-invoke"
  description        = "Allows EventBridge to invoke the skylift.dev API destination"
  assume_role_policy = data.aws_iam_policy_document.events_assume_role.json

  tags = var.tags
}

resource "aws_iam_role_policy" "invoke" {
  provider = aws.us_east_1

  name   = "InvokeApiDestination"
  role   = aws_iam_role.invoke.id
  policy = data.aws_iam_policy_document.invoke_api_destination.json
}

resource "aws_cloudwatch_event_target" "this" {
  provider = aws.us_east_1

  rule     = aws_cloudwatch_event_rule.this.name
  arn      = aws_cloudwatch_event_api_destination.this.arn
  role_arn = aws_iam_role.invoke.arn

  retry_policy {
    maximum_event_age_in_seconds = 86400
    maximum_retry_attempts       = 185
  }

  dynamic "dead_letter_config" {
    for_each = var.create_dlq ? [1] : []

    content {
      arn = aws_sqs_queue.dlq[0].arn
    }
  }
}

# Dead-letter queue for undeliverable events
resource "aws_sqs_queue" "dlq" {
  provider = aws.us_east_1
  count    = var.create_dlq ? 1 : 0

  name                      = "${var.name_prefix}-dlq"
  message_retention_seconds = var.dlq_message_retention_seconds
  sqs_managed_sse_enabled   = true

  tags = var.tags
}

data "aws_iam_policy_document" "dlq" {
  provider = aws.us_east_1
  count    = var.create_dlq ? 1 : 0

  statement {
    effect    = "Allow"
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.dlq[0].arn]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"]
    }

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [aws_cloudwatch_event_rule.this.arn]
    }
  }
}

resource "aws_sqs_queue_policy" "dlq" {
  provider = aws.us_east_1
  count    = var.create_dlq ? 1 : 0

  queue_url = aws_sqs_queue.dlq[0].id
  policy    = data.aws_iam_policy_document.dlq[0].json
}

# Optional CloudTrail trail (management events, all regions)
resource "aws_s3_bucket" "trail" {
  provider = aws.us_east_1
  count    = local.create_trail_bucket ? 1 : 0

  bucket = local.trail_bucket_name

  tags = var.tags
}

resource "aws_s3_bucket_public_access_block" "trail" {
  provider = aws.us_east_1
  count    = local.create_trail_bucket ? 1 : 0

  bucket                  = aws_s3_bucket.trail[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "trail" {
  provider = aws.us_east_1
  count    = local.create_trail_bucket ? 1 : 0

  bucket = aws_s3_bucket.trail[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

data "aws_iam_policy_document" "trail_bucket" {
  provider = aws.us_east_1
  count    = local.create_trail_bucket ? 1 : 0

  statement {
    sid       = "AWSCloudTrailAclCheck"
    effect    = "Allow"
    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.trail[0].arn]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid       = "AWSCloudTrailWrite"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.trail[0].arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.trail[0].arn, "${aws_s3_bucket.trail[0].arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "trail" {
  provider = aws.us_east_1
  count    = local.create_trail_bucket ? 1 : 0

  bucket = aws_s3_bucket.trail[0].id
  policy = data.aws_iam_policy_document.trail_bucket[0].json

  depends_on = [aws_s3_bucket_public_access_block.trail]
}

resource "aws_cloudtrail" "this" {
  provider = aws.us_east_1
  count    = var.create_trail ? 1 : 0

  name                          = local.trail_name
  s3_bucket_name                = local.trail_bucket_name
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_logging                = true

  event_selector {
    read_write_type           = "All"
    include_management_events = true
  }

  tags = var.tags

  depends_on = [aws_s3_bucket_policy.trail]
}
