/**
* # `skylift.dev` Azure Account Setup Module
*
* This Terraform module onboards a Microsoft Entra ID (Azure AD) tenant to `skylift.dev`. It creates an app registration and service principal in your tenant that Skylift uses to synchronize Entra ID groups and add or remove users to grant time-boxed access.
*
* ## Features
*
* - Creates an app registration and service principal in your tenant.
* - Adds a federated identity credential that trusts Skylift's Fly.io OIDC tokens, so no client secret or certificate is created or stored.
* - Requests Microsoft Graph application permissions and (optionally) grants admin consent:
*   - `Group.Read.All`: list and read groups, and create `/groups` change-notification subscriptions for real-time sync
*   - `GroupMember.ReadWrite.All`: add and remove group members
*   - `User.Read.All`: resolve users and their group memberships
* - Outputs the `tenant_id` and `client_id` to enter in Skylift's Azure AD account form.
*
* ## Usage
*
* ```hcl
* module "skylift_app_registration" {
*   source = "./azure/account-setup/app-registration"
*
*   # The Skylift OIDC issuer and subject are available in the Skylift docs
*   skylift_oidc_issuer  = "https://oidc.fly.io/<skylift-org>"
*   skylift_oidc_subject = "<skylift OIDC subject>"
* }
* ```
*
* ## License
*
* This module is provided as-is for use with skylift.dev infrastructure.
*
*/

locals {
  # Microsoft Graph application permissions (app roles) requested by Skylift.
  graph_application_permissions = [
    # List groups, read a single group, and create /groups change-notification
    # subscriptions (least-privileged permission for group subscriptions).
    "Group.Read.All",
    # Add and remove group members when granting or revoking access.
    "GroupMember.ReadWrite.All",
    # Resolve users and their memberships (/users/{id}/memberOf).
    "User.Read.All",
  ]

  # The caller is always an owner so it can manage the app after creation.
  owners = distinct(concat([data.azuread_client_config.current.object_id], var.owners))
}

data "azuread_client_config" "current" {}

data "azuread_application_published_app_ids" "well_known" {}

data "azuread_service_principal" "msgraph" {
  client_id = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]
}

resource "azuread_application" "this" {
  display_name = var.application_name
  description  = "Allows Skylift (skylift.dev) to synchronize Entra ID groups and manage group memberships to grant time-boxed access"
  owners       = local.owners

  # Implicit grant is intentionally left disabled; authentication uses a
  # federated identity credential only.

  required_resource_access {
    resource_app_id = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]

    dynamic "resource_access" {
      for_each = local.graph_application_permissions

      content {
        id   = data.azuread_service_principal.msgraph.app_role_ids[resource_access.value]
        type = "Role"
      }
    }
  }
}

resource "azuread_service_principal" "this" {
  client_id = azuread_application.this.client_id
  owners    = local.owners
}

# Trust Skylift's Fly.io OIDC tokens; Skylift exchanges them for a Graph token
# using client_assertion.
resource "azuread_application_federated_identity_credential" "skylift" {
  application_id = azuread_application.this.id
  display_name   = "skylift"
  description    = "Trusts Skylift's Fly.io OIDC tokens"
  issuer         = var.skylift_oidc_issuer
  subject        = var.skylift_oidc_subject
  audiences      = [var.skylift_oidc_audience]
}

# Admin consent for the Graph application permissions.
resource "azuread_app_role_assignment" "graph" {
  for_each = var.grant_admin_consent ? toset(local.graph_application_permissions) : toset([])

  app_role_id         = data.azuread_service_principal.msgraph.app_role_ids[each.value]
  principal_object_id = azuread_service_principal.this.object_id
  resource_object_id  = data.azuread_service_principal.msgraph.object_id
}
