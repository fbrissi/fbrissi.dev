# Terraform

## Backend and workflow

HCP Terraform is no longer used. The state lives in S3 under the key
`state/fbrissi/fbrissi.dev/infra.tfstate` (partial `backend "s3" {}` in
`versions.tf`, S3 native lock). The backend bucket, the GitHub OIDC plan and
apply roles and the secret below come from a bootstrap root outside this
repository.

[`.github/workflows/terraform.yml`](../.github/workflows/terraform.yml) calls
the shared
[`terraform.yml`](https://github.com/fbrissi/github-actions/blob/main/docs/workflows/terraform.md)
workflow with the root `infra` (this directory): every pull request that changes
it gets a plan comment, and `/apply` applies the saved plan of the reviewed
commit. Apply before merging: the release no longer waits for an apply after the
merge. `/apply` runs only while every other check of the head is green
(`require-green-checks`), and the required `terraform` status stays pending
until the plan's changes are applied, so a pull request with Terraform changes
cannot merge (and deploy) before a successful apply.

### Credentials secret

Secrets live only in AWS Secrets Manager, and Terraform never stores a secret
in the state or a saved plan: the provider credential variables are
`ephemeral`. The workflow exports the keys of a JSON secret (masked): plans
read `terraform/fbrissi/fbrissi.dev/plan`, with read-only credentials, because
the plan role trusts pull requests; applies read `terraform/fbrissi/fbrissi.dev`,
with write credentials, through the `terraform-infra` environment. Both hold the
same keys:

| Key | Used by | Plan credential | Apply credential |
| --- | --- | --- | --- |
| `TF_VAR_CLOUDFLARE_API_TOKEN` | Cloudflare provider | Account API token `fbrissi.dev Terraform plan (read-only)` | Account API token `fbrissi.dev Terraform apply (write)` |
| `TF_VAR_GITHUB_APP_ID` | GitHub provider | `rissi-terraform-plan` App (Variables read) | `rissi-terraform` App |
| `TF_VAR_GITHUB_APP_INSTALLATION_ID` | GitHub provider | same App | same App |
| `TF_VAR_GITHUB_APP_PEM_FILE` | GitHub provider | same App | same App |
| `TF_VAR_SENTRY_AUTH_TOKEN` | Sentry provider | Internal integration `fbrissi.dev Terraform plan (read-only)` | Internal integration `fbrissi.dev Terraform apply (write)` |

AWS needs no key: the provider uses the OIDC role of the job.

### Moved out of Terraform

These objects keep a secret value in their state, so they were removed from the
configuration without being destroyed: they still exist and keep working, but
Terraform no longer creates, rotates or deletes them. Each is to move into
Secrets Manager with a rotator from `fbrissi/secrets-rotation`.

| Former address | Live object |
| --- | --- |
| `cloudflare_account_token.deploy` | Cloudflare deployment token (GitHub secret `CLOUDFLARE_DEPLOY_API_TOKEN`) |
| `cloudflare_turnstile_widget.contact_form` | Turnstile widget `fbrissi-dev-contact-form` (GitHub secret `TURNSTILE_SECRET_KEY`); its domains are no longer updated when the sandbox is turned on or off |
| `aws_iam_access_key.gmail_smtp` | SES SMTP key of the `fbrissi-dev-gmail-smtp` user (Gmail and Spark "Send mail as"; former outputs `gmail_smtp_username` and `gmail_smtp_password`) |
| `aws_iam_access_key.study_group_mailer` | SES key of the study group mailer (GitHub secrets `STUDY_GROUP_SES_ACCESS_KEY_ID`, `STUDY_GROUP_SES_SECRET_ACCESS_KEY`) |
| `aws_iam_access_key.study_group_mailer_sandbox` | Sandbox mailer key (none while the sandbox is off; GitHub secrets `STUDY_GROUP_SANDBOX_SES_*`) |
| `random_password.study_group_unsubscribe_secret` | Unsubscribe link signing secret (GitHub secret `STUDY_GROUP_UNSUBSCRIBE_SECRET`); never rotate it, links already sent would break |
| `sentry_key.production` | Sentry client key `production` and the public `SENTRY_DSN` repository variable derived from it (`github_actions_variable.sentry_dsn`) |
| `github_actions_secret.*` (10) | `TURNSTILE_SECRET_KEY`, `CLOUDFLARE_DEPLOY_API_TOKEN`, `STUDY_GROUP_SES_ACCESS_KEY_ID`, `STUDY_GROUP_SES_SECRET_ACCESS_KEY`, `STUDY_GROUP_SANDBOX_SES_ACCESS_KEY_ID`, `STUDY_GROUP_SANDBOX_SES_SECRET_ACCESS_KEY`, `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_OAUTH_CLIENT_SECRET`, `STUDY_GROUP_PLATFORM_ADMIN_EMAILS`, `STUDY_GROUP_UNSUBSCRIBE_SECRET` |

The Terraform variables `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_OAUTH_CLIENT_SECRET`
and `STUDY_GROUP_PLATFORM_ADMIN_EMAILS` fed only those secrets and are gone.
The Turnstile site key variables (`NEXT_PUBLIC_TURNSTILE_SITE_KEY`,
`VITE_TURNSTILE_SITE_KEY`) stay managed, read from the widget list.
`rotate-credentials.yml` replaced these objects through HCP Terraform and was
removed.

### First plan on S3: state cleanup

The HCP Terraform state was copied to S3 unchanged.
[`state_cleanup.tf`](state_cleanup.tf) forgets the objects moved out of
Terraform without destroying them. The first plan must show only those removals
("will no longer be managed by Terraform"). Any create, replace or destroy is a
stop: do not `/apply`. Remove `state_cleanup.tf` after the first apply on S3.

## Credential permissions

Each provider authenticates with a credential created by hand, so a new
resource type can need a permission the credential lacks. The plan or apply
then fails on the pull request.

| Provider | Credential | Permissions |
| --- | --- | --- |
| Cloudflare | Account API tokens in the `TF_VAR_CLOUDFLARE_API_TOKEN` key of each credentials secret | Apply: [`cloudflare-token-permissions.json`](cloudflare-token-permissions.json). Plan: the Read group of each |
| AWS | Plan and apply roles of the Terraform workflow, assumed through GitHub OIDC | Bootstrap root |
| GitHub | `rissi-terraform` GitHub App | Root README, "GitHub Secrets and Variables" |
| Sentry | Internal integration tokens of the `oliblish` Sentry organization in the `TF_VAR_SENTRY_AUTH_TOKEN` key of each credentials secret | Apply: Team and Project Read & Write, Organization Read (`sentry.tf`: team and project settings). Plan: Team, Project and Organization Read. No automated check |

[`cloudflare-token-permissions.json`](cloudflare-token-permissions.json) is the
only list of Cloudflare permission groups the token needs. It maps every
`cloudflare_*` resource and data source type to API permission group names,
taken from the `x-api-token-group` values of the
[Cloudflare OpenAPI spec](https://github.com/cloudflare/api-schemas). The format
is documented in the shared
[`terraform-permissions`](https://github.com/fbrissi/github-actions/tree/main/actions/terraform-permissions)
action.

The `Terraform / Cloudflare token permissions` job in
`.github/workflows/quality-checks.yml` calls the shared
[`terraform-permissions`](https://github.com/fbrissi/github-actions#terraform-permissions)
reusable workflow in `static` mode: it fails when a `.tf` file uses a Cloudflare
type missing from the manifest, or the manifest lists one no longer used. It
does not read the token: the apply token lives only in Secrets Manager, out of
reach of pull requests, so a missing permission shows in the plan or the apply.

To add a permission:

1. Add the type and its groups to the manifest.
2. In the Cloudflare dashboard, edit `fbrissi.dev Terraform apply (write)` and
   add the permission group; add its Read group to
   `fbrissi.dev Terraform plan (read-only)`.
3. If you rolled a token instead, update the `TF_VAR_CLOUDFLARE_API_TOKEN` key
   of its credentials secret.
4. Re-run the plan.

The token also needs Account API Tokens Read (granted by Account API Tokens
Write) so the live check can read its own policies.

Current Cloudflare resource types and what they need are listed in the manifest.
The R2 bucket for group icons (`r2.tf`, `cloudflare_r2_bucket`) needs **Workers
R2 Storage Write** on the account scope of the Terraform token, and R2 must be
enabled on the account first. The deployment token (no longer managed here) has
Workers R2 Storage Read, for deploying the study group API Worker with its R2
binding.
