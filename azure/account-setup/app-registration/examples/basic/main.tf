provider "azuread" {}

variable "skylift_oidc_issuer" {
  description = "Skylift's Fly.io OIDC issuer (see the Skylift docs)"
  type        = string
  default     = "https://oidc.fly.io/example-org"
}

variable "skylift_oidc_subject" {
  description = "Skylift's OIDC subject (see the Skylift docs)"
  type        = string
  default     = "example-org:example-app:example-machine"
}

module "skylift_app_registration" {
  source = "../../"

  skylift_oidc_issuer  = var.skylift_oidc_issuer
  skylift_oidc_subject = var.skylift_oidc_subject
}

output "tenant_id" {
  value = module.skylift_app_registration.tenant_id
}

output "client_id" {
  value = module.skylift_app_registration.client_id
}
