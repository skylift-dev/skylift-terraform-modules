# skylift-terraform-modules
Example Terraform modules for setting up skylift.dev

## Modules

| Module | Path | Description |
|--------|------|-------------|
| IAM cross-account role | [`aws/account-setup/iam-cross-account-role`](aws/account-setup/iam-cross-account-role) | Role that `skylift.dev` assumes to read and sync IAM groups and memberships |
| Real-time sync (EventBridge) | [`aws/realtime-sync/eventbridge`](aws/realtime-sync/eventbridge) | Forwards IAM group and membership changes from CloudTrail via EventBridge to `skylift.dev` (rule lives in `us-east-1`; requires an `aws.us_east_1` provider alias) |
