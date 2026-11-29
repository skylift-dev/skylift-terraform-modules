# `skylift.dev` Azure Account Setup Module

Onboarding for Skylift's Microsoft Entra ID (Azure AD) integration, including real-time sync. The module creates an app registration and service principal in **your** tenant, trusts Skylift through a federated identity credential (no secrets), and grants the Microsoft Graph application permissions Skylift needs.

## Prerequisites

- **Application Administrator** (or equivalent) to create the app registration and service principal.
- **Privileged Role Administrator** or **Global Administrator** to grant admin consent. Without one of these roles, set `grant_admin_consent = false` and grant consent in the Entra portal (App registrations > your app > API permissions > Grant admin consent).
- The OIDC issuer and subject: get them from the Skylift docs or the Azure AD account form in Skylift.

## Usage

```hcl
provider "azuread" {}

module "skylift_app_registration" {
  source = "./azure/account-setup/app-registration"

  # Available in the Skylift docs / account form
  skylift_oidc_issuer  = "https://oidc.fly.io/<skylift-org>"
  skylift_oidc_subject = "<skylift OIDC subject>"

  # Set to false if you are not a Privileged Role Administrator / Global
  # Administrator, then consent in the portal.
  # grant_admin_consent = false
}

output "tenant_id" {
  value = module.skylift_app_registration.tenant_id
}

output "client_id" {
  value = module.skylift_app_registration.client_id
}
```

See [`examples/basic`](./examples/basic) for a complete example.

## Next steps

1. Enter the `tenant_id` and `client_id` outputs in Skylift's Azure AD account form.
2. Click **Test**.
3. Enable **Real-time sync** on the account card.

Skylift creates and renews the Microsoft Graph change-notification subscription itself. No further customer infrastructure is needed.

## Existing hand-made apps

If you already created the app registration by hand, make sure it has the `Group.Read.All` **application** permission with admin consent. Otherwise enabling real-time sync will fail with a message naming the missing permission.

## Permissions

All permissions are Microsoft Graph **application** permissions.

| Permission | Why it is needed |
|------------|------------------|
| `Group.Read.All` | List groups, read a single group, and create `/groups` change-notification subscriptions for real-time sync (the least-privileged permission for this) |
| `GroupMember.ReadWrite.All` | Add and remove group members to grant and revoke access |
| `User.Read.All` | Resolve users and their group memberships (`/users/{id}/memberOf`) |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| `application_name` | Display name of the app registration | `string` | `"Skylift"` | no |
| `skylift_oidc_issuer` | Skylift's Fly.io OIDC issuer; must start with `https://` | `string` | n/a | yes |
| `skylift_oidc_subject` | Skylift's OIDC subject; must not be empty | `string` | n/a | yes |
| `skylift_oidc_audience` | Audience of the federated credential | `string` | `"api://AzureADTokenExchange"` | no |
| `grant_admin_consent` | Create the app role assignments (admin consent) | `bool` | `true` | no |
| `owners` | Extra owner object IDs; the current caller is always added | `list(string)` | `[]` | no |

## Outputs

| Name | Description |
|------|-------------|
| `tenant_id` | Entra ID tenant ID |
| `client_id` | Application (client) ID |
| `application_object_id` | Object ID of the app registration |
| `service_principal_object_id` | Object ID of the service principal |
| `graph_permissions` | Graph application permissions granted |

## Removal

Removing the app registration (for example with `terraform destroy`) breaks Skylift sync for that tenant, including real-time sync.

## License

This module is provided as-is for use with skylift.dev infrastructure.
