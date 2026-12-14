# The Turnstile widget holds its secret in its state, so it is no longer managed here (terraform/README.md); its public
# site key is read from the widget list, which has no secret.
data "cloudflare_turnstile_widgets" "all" {
  account_id = local.cloudflare_account_id
}

locals {
  turnstile_site_key = one([
    for widget in data.cloudflare_turnstile_widgets.all.result : widget.sitekey if widget.name == "${local.project_name}-contact-form"
  ])
}

# The public key is a repository variable because it is embedded in the static build.
resource "github_actions_variable" "turnstile_site_key" {
  repository    = local.github_repository
  variable_name = "NEXT_PUBLIC_TURNSTILE_SITE_KEY"
  value         = local.turnstile_site_key
}

resource "github_actions_variable" "turnstile_site_key_legacy" {
  repository    = local.github_repository
  variable_name = "VITE_TURNSTILE_SITE_KEY"
  value         = local.turnstile_site_key
}
