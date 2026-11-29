output "topic_id" {
  description = "ID of the Pub/Sub topic that receives the log sink events"
  value       = google_pubsub_topic.events.id
}

output "subscription_id" {
  description = "ID of the push subscription that delivers events to Skylift"
  value       = google_pubsub_subscription.push.id
}

output "sink_writer_identity" {
  description = "Service account identity the organization log sink publishes as"
  value       = google_logging_organization_sink.this.writer_identity
}

output "log_filter" {
  description = "Cloud Logging filter used by the organization sink"
  value       = local.log_filter
}

output "method_names" {
  description = "Admin audit log methodName values forwarded to Skylift"
  value       = local.skylift_method_names
}

output "dead_letter_topic_id" {
  description = "ID of the dead-letter topic, or null when create_dead_letter is false"
  value       = var.create_dead_letter ? google_pubsub_topic.dead_letter[0].id : null
}
