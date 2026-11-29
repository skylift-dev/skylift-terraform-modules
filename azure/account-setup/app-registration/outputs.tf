output "tenant_id" {
  description = "Entra ID tenant ID; enter this in Skylift's Azure AD account form"
  value       = data.azuread_client_config.current.tenant_id
}

output "client_id" {
  description = "Application (client) ID of the app registration; enter this in Skylift's Azure AD account form"
  value       = azuread_application.this.client_id
}

output "application_object_id" {
  description = "Object ID of the app registration"
  value       = azuread_application.this.object_id
}

output "service_principal_object_id" {
  description = "Object ID of the service principal in your tenant"
  value       = azuread_service_principal.this.object_id
}

output "graph_permissions" {
  description = "Microsoft Graph application permissions granted to the app"
  value       = local.graph_application_permissions
}
