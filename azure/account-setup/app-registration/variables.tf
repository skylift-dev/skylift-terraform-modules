variable "application_name" {
  description = "Display name of the Entra ID app registration to create"
  type        = string
  default     = "Skylift"

  validation {
    condition     = length(trimspace(var.application_name)) > 0
    error_message = "The application_name must not be empty."
  }
}

variable "skylift_oidc_issuer" {
  description = "Skylift's Fly.io OIDC issuer URL, available in the Skylift docs and the Azure AD account form"
  type        = string

  validation {
    condition     = startswith(var.skylift_oidc_issuer, "https://")
    error_message = "The skylift_oidc_issuer must start with https://."
  }
}

variable "skylift_oidc_subject" {
  description = "Subject claim of Skylift's Fly.io OIDC token, available in the Skylift docs and the Azure AD account form"
  type        = string

  validation {
    condition     = length(trimspace(var.skylift_oidc_subject)) > 0
    error_message = "The skylift_oidc_subject must not be empty."
  }
}

variable "skylift_oidc_audience" {
  description = "Audience of the federated identity credential"
  type        = string
  default     = "api://AzureADTokenExchange"

  validation {
    condition     = length(trimspace(var.skylift_oidc_audience)) > 0
    error_message = "The skylift_oidc_audience must not be empty."
  }
}

variable "grant_admin_consent" {
  description = "Create the app role assignments that grant admin consent for the Microsoft Graph permissions. Requires the applier to be a Privileged Role Administrator or Global Administrator. If false, consent must be granted manually in the Entra portal."
  type        = bool
  default     = true
}

variable "owners" {
  description = "Object IDs of additional owners of the application and service principal. The identity running Terraform is always added as an owner."
  type        = list(string)
  default     = []
}
