output "rule_arn" {
  description = "ARN of the EventBridge rule matching IAM group events"
  value       = aws_cloudwatch_event_rule.this.arn
}

output "api_destination_arn" {
  description = "ARN of the EventBridge API destination pointing at Skylift"
  value       = aws_cloudwatch_event_api_destination.this.arn
}

output "connection_arn" {
  description = "ARN of the EventBridge connection holding the Skylift shared secret"
  value       = aws_cloudwatch_event_connection.this.arn
}

output "dlq_arn" {
  description = "ARN of the dead-letter queue, or null when create_dlq is false"
  value       = one(aws_sqs_queue.dlq[*].arn)
}

output "dlq_url" {
  description = "URL of the dead-letter queue, or null when create_dlq is false"
  value       = one(aws_sqs_queue.dlq[*].url)
}

output "event_names" {
  description = "IAM event names forwarded to Skylift"
  value       = local.skylift_event_names
}

output "trail_arn" {
  description = "ARN of the CloudTrail trail, or null when create_trail is false"
  value       = one(aws_cloudtrail.this[*].arn)
}
