# `skylift.dev` GCP Real-time Sync (Pub/Sub) Module

Forwards Google Cloud Identity / Google Workspace group and membership changes to `skylift.dev` in near real time.

The module creates an organization-level log sink that selects group-related **admin audit log** entries, a Pub/Sub topic that receives them, and a **push subscription** that delivers each event to the Skylift ingest endpoint (`POST /v1/events/gcpiam/{account_gid}`). Each delivery carries a Google-signed OIDC token issued for your existing Skylift service account; there is no shared secret.

Events forwarded (`protoPayload.methodName`):

- `google.admin.AdminService.createGroup`
- `google.admin.AdminService.deleteGroup`
- `google.admin.AdminService.changeGroupSetting`
- `google.admin.AdminService.addGroupMember`
- `google.admin.AdminService.removeGroupMember`

## Prerequisites

1. **Share Workspace audit logs with Cloud Logging.** A Workspace or Cloud Identity **super admin** must enable this in the Admin console: Account settings → Legal and compliance → "Sharing options" → "Share data with Google Cloud services". Without it, no admin audit events reach Cloud Logging and the sink has nothing to forward.
2. **Edition support.** Support on **Cloud Identity Free is not verified**. Treat it as unsupported until confirmed for your tenant.
3. **Permissions for whoever runs `terraform apply`:**
   - `roles/logging.configWriter` on the organization (to create the org sink);
   - Pub/Sub admin (`roles/pubsub.admin`) on the project;
   - `iam.serviceAccounts.setIamPolicy` on the Skylift service account (for example via `roles/iam.serviceAccountAdmin`);
   - `resourcemanager.projects.get` on the project (read the project number).
4. **The Pub/Sub API** (`pubsub.googleapis.com`) must be enabled in `project_id`.

## Inputs you get from Skylift

Both values are shown on the Skylift account card under **Real-time sync**:

- `skylift_push_endpoint`: the ingest URL. It is also used as the OIDC token audience, so it must be copied exactly.
- `push_service_account_email`: the service account already configured for your Skylift account. Do not create a new one.

## Usage

```hcl
module "skylift_realtime_sync" {
  source = "./gcp/realtime-sync/pubsub"

  org_id                     = "123456789012"
  project_id                 = "my-skylift-project"
  skylift_push_endpoint      = "https://<skylift ingest host>/v1/events/gcpiam/<account_gid>"
  push_service_account_email = "skylift@my-skylift-project.iam.gserviceaccount.com"

  # Optional
  name_prefix        = "skylift-realtime"
  create_dead_letter = true
  labels = {
    managed-by = "terraform"
  }
}
```

See [`examples/basic`](./examples/basic) for a complete example.

## Resources created

| Resource | Purpose |
|----------|---------|
| `google_pubsub_topic.events` (`<prefix>-events`) | Receives filtered log entries |
| `google_logging_organization_sink.this` (`<prefix>-sink`) | Org-wide sink (`include_children = true`) |
| `google_pubsub_topic_iam_member.sink_publisher` | Lets the sink writer identity publish |
| `google_pubsub_subscription.push` (`<prefix>-push`) | Push delivery to Skylift with OIDC auth |
| `google_service_account_iam_member.pubsub_token_creator` | Lets the Pub/Sub service agent mint OIDC tokens as the Skylift service account |
| `google_pubsub_topic.dead_letter`, `google_pubsub_subscription.dead_letter` | Optional dead-letter topic and pull subscription |
| IAM members for the Pub/Sub service agent | Publisher on the dead-letter topic, subscriber on the push subscription |

The sink filter is:

```
protoPayload.serviceName="admin.googleapis.com" AND protoPayload.methodName=("google.admin.AdminService.createGroup" OR "google.admin.AdminService.deleteGroup" OR "google.admin.AdminService.changeGroupSetting" OR "google.admin.AdminService.addGroupMember" OR "google.admin.AdminService.removeGroupMember")
```

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| `org_id` | Numeric organization ID | `string` | n/a | yes |
| `project_id` | Project hosting the topic and subscriptions | `string` | n/a | yes |
| `skylift_push_endpoint` | Skylift ingest URL (`https://`), also the OIDC audience | `string` | n/a | yes |
| `push_service_account_email` | Skylift service account email (`...gserviceaccount.com`) | `string` | n/a | yes |
| `name_prefix` | Prefix for resource names | `string` | `"skylift-realtime"` | no |
| `create_dead_letter` | Create dead-letter topic and pull subscription | `bool` | `true` | no |
| `labels` | Labels for topics and subscriptions | `map(string)` | `{}` | no |
| `max_delivery_attempts` | Failed deliveries before dead-lettering (5-100) | `number` | `10` | no |
| `message_retention_duration` | Message retention (`600s`-`604800s`) | `string` | `"604800s"` | no |

## Outputs

| Name | Description |
|------|-------------|
| `topic_id` | Pub/Sub topic ID |
| `subscription_id` | Push subscription ID |
| `sink_writer_identity` | Writer identity of the organization sink |
| `log_filter` | Sink filter |
| `method_names` | Forwarded `methodName` values |
| `dead_letter_topic_id` | Dead-letter topic ID, or `null` when disabled |

## Latency and coverage

- **Latency:** typically **minutes**, not seconds, because Workspace admin audit logs are themselves delayed before they appear in Cloud Logging.
- **Directory sync:** changes made by directory sync tools (Google Cloud Directory Sync, SCIM provisioning) may not appear in admin audit logs. Skylift catches these in its **nightly sync**.

## Verifying

After `terraform apply`, make a group change in the Admin console (for example add a member to a test group). Within a few minutes the **Real-time sync** card on your Skylift account should turn **Active**. If it does not, check the push subscription's delivery metrics and the dead-letter subscription (below).

## Dead-lettering

When `create_dead_letter = true`, a message that fails delivery `max_delivery_attempts` times (default 10) is moved to `<prefix>-dead-letter`. The pull subscription `<prefix>-dead-letter-sub` retains these messages for `message_retention_duration`, so you can inspect them:

```sh
gcloud pubsub subscriptions pull <prefix>-dead-letter-sub --project <project_id> --limit 10
```

Pulling without `--auto-ack` leaves messages in place. Contact Skylift support if events accumulate there.

## Removal

Run `terraform destroy` for the module (or remove the module block and apply). This deletes the sink, topics, subscriptions and IAM bindings. Real-time sync stops, and Skylift falls back to its nightly sync. The Workspace "Share data with Google Cloud services" setting and the Skylift service account itself are not managed by this module and are left untouched.

## License

This module is provided as-is for use with skylift.dev infrastructure.
