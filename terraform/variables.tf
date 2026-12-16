# Provider credentials only, so they are ephemeral: never written to the state or a saved plan. The Terraform workflow
# exports them as TF_VAR_<name> from the Secrets Manager secret terraform/fbrissi/fbrissi.dev (terraform/README.md).
variable "CLOUDFLARE_API_TOKEN" {
  type      = string
  sensitive = true
  ephemeral = true
}

variable "GITHUB_APP_ID" {
  type      = string
  ephemeral = true
}

variable "GITHUB_APP_INSTALLATION_ID" {
  type      = string
  ephemeral = true
}

variable "GITHUB_APP_PEM_FILE" {
  type      = string
  sensitive = true
  ephemeral = true
}

# Internal integration token of the oliblish Sentry organization.
variable "SENTRY_AUTH_TOKEN" {
  type      = string
  sensitive = true
  ephemeral = true
}
