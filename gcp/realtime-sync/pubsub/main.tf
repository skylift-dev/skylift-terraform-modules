/**
* # `skylift.dev` GCP Real-time Sync (Pub/Sub) Module
*
* This Terraform module forwards Google Cloud Identity / Google Workspace group and membership changes to `skylift.dev` in near real time. It reads the Workspace admin audit logs (shared to Cloud Logging) through an organization log sink and delivers them to Skylift through an authenticated Pub/Sub push subscription.
*
* ## Features
*
* - Creates a Pub/Sub topic and an organization-level log sink that matches only the group admin events Skylift understands:
*   - createGroup
*   - deleteGroup
*   - changeGroupSetting
*   - addGroupMember
*   - removeGroupMember
* - Grants the sink's writer identity permission to publish to the topic
* - Creates a push subscription to the Skylift ingest endpoint, authenticated with a Google-signed OIDC token (no shared secret)
* - Allows the Pub/Sub service agent to mint OIDC tokens as the Skylift service account
* - Optionally creates a dead-letter topic and pull subscription so undeliverable events are retained and inspectable
*
* ## Usage
*
* ```hcl
* module "skylift_realtime_sync" {
*   source = "./gcp/realtime-sync/pubsub"
*
*   org_id     = "123456789012"
*   project_id = "my-skylift-project"
*   # Both values are shown on the Skylift account card under Real-time sync
*   skylift_push_endpoint      = "https://<skylift ingest host>/v1/events/gcpiam/<account_gid>"
*   push_service_account_email = "skylift@my-skylift-project.iam.gserviceaccount.com"
*
*   labels = {
*     environment = "production"
*     managed-by  = "terraform"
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
  # Must match the methodName values accepted by the Skylift adapter, in this order.
  skylift_method_names = [
    "google.admin.AdminService.createGroup",
    "google.admin.AdminService.deleteGroup",
    "google.admin.AdminService.changeGroupSetting",
    "google.admin.AdminService.addGroupMember",
    "google.admin.AdminService.removeGroupMember",
  ]

  log_filter = format(
    "protoPayload.serviceName=\"admin.googleapis.com\" AND protoPayload.methodName=(%s)",
    join(" OR ", [for m in local.skylift_method_names : format("\"%s\"", m)])
  )

  pubsub_service_agent = "serviceAccount:service-${data.google_project.this.number}@gcp-sa-pubsub.iam.gserviceaccount.com"
}

data "google_project" "this" {
  project_id = var.project_id
}

# Topic receiving the filtered admin audit log entries
resource "google_pubsub_topic" "events" {
  project = var.project_id
  name    = "${var.name_prefix}-events"
  labels  = var.labels
}

# Organization-wide log sink for Workspace / Cloud Identity group admin events
resource "google_logging_organization_sink" "this" {
  name             = "${var.name_prefix}-sink"
  org_id           = var.org_id
  description      = "Forwards Workspace group admin audit events to Skylift"
  include_children = true
  destination      = "pubsub.googleapis.com/${google_pubsub_topic.events.id}"
  filter           = local.log_filter
}

# Allow the sink to publish to the topic
resource "google_pubsub_topic_iam_member" "sink_publisher" {
  project = var.project_id
  topic   = google_pubsub_topic.events.name
  role    = "roles/pubsub.publisher"
  member  = google_logging_organization_sink.this.writer_identity
}

# Allow the Pub/Sub service agent to mint OIDC tokens as the Skylift service account
resource "google_service_account_iam_member" "pubsub_token_creator" {
  service_account_id = "projects/${var.project_id}/serviceAccounts/${var.push_service_account_email}"
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = local.pubsub_service_agent
}

# Push subscription delivering events to Skylift
resource "google_pubsub_subscription" "push" {
  project = var.project_id
  name    = "${var.name_prefix}-push"
  topic   = google_pubsub_topic.events.id
  labels  = var.labels

  ack_deadline_seconds       = 30
  message_retention_duration = var.message_retention_duration

  push_config {
    push_endpoint = var.skylift_push_endpoint

    oidc_token {
      service_account_email = var.push_service_account_email
      audience              = var.skylift_push_endpoint
    }
  }

  retry_policy {
    minimum_backoff = "10s"
    maximum_backoff = "600s"
  }

  # Never expire
  expiration_policy {
    ttl = ""
  }

  dynamic "dead_letter_policy" {
    for_each = var.create_dead_letter ? [1] : []

    content {
      dead_letter_topic     = google_pubsub_topic.dead_letter[0].id
      max_delivery_attempts = var.max_delivery_attempts
    }
  }

  depends_on = [
    google_service_account_iam_member.pubsub_token_creator,
    google_pubsub_topic_iam_member.dead_letter_publisher,
  ]
}

# Dead-letter topic for messages Skylift could not acknowledge
resource "google_pubsub_topic" "dead_letter" {
  count = var.create_dead_letter ? 1 : 0

  project = var.project_id
  name    = "${var.name_prefix}-dead-letter"
  labels  = var.labels
}

# Pull subscription so dead-lettered messages are retained and can be inspected
resource "google_pubsub_subscription" "dead_letter" {
  count = var.create_dead_letter ? 1 : 0

  project = var.project_id
  name    = "${var.name_prefix}-dead-letter-sub"
  topic   = google_pubsub_topic.dead_letter[0].id
  labels  = var.labels

  ack_deadline_seconds       = 30
  message_retention_duration = var.message_retention_duration

  expiration_policy {
    ttl = ""
  }
}

# The Pub/Sub service agent publishes dead-lettered messages...
resource "google_pubsub_topic_iam_member" "dead_letter_publisher" {
  count = var.create_dead_letter ? 1 : 0

  project = var.project_id
  topic   = google_pubsub_topic.dead_letter[0].name
  role    = "roles/pubsub.publisher"
  member  = local.pubsub_service_agent
}

# ...and acknowledges them on the source subscription
resource "google_pubsub_subscription_iam_member" "dead_letter_subscriber" {
  count = var.create_dead_letter ? 1 : 0

  project      = var.project_id
  subscription = google_pubsub_subscription.push.name
  role         = "roles/pubsub.subscriber"
  member       = local.pubsub_service_agent
}
