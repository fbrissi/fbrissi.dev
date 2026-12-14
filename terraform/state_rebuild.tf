# Rebuilds the state lost with HCP Terraform by importing every managed object into the new S3 state. Remove this file
# after the first apply on S3. That first plan must show only imports (and the in-place updates they reveal); any
# create, replace or destroy is a stop (terraform/README.md). The imports of email routing and of the SES identity live
# next to their resources (worker.tf, ses.tf) and stay.
#
# IDs come from the configuration or from data source lookups; an import with a lookup runs only when the lookup found
# exactly one object, so a missing object shows as a create instead of failing the plan. Sandbox imports run only
# while the sandbox is enabled (locals.tf).

data "cloudflare_dns_records" "zone" {
  zone_id   = local.cloudflare_zone_id
  max_items = 1000
}

data "cloudflare_queues" "all" {
  account_id = local.cloudflare_account_id
  max_items  = 1000
}

data "cloudflare_d1_databases" "all" {
  account_id = local.cloudflare_account_id
  max_items  = 1000
}

data "cloudflare_email_routing_rules" "zone" {
  zone_id   = local.cloudflare_zone_id
  max_items = 1000
}

# Order of the Easy DKIM tokens, which cloudflare_dns_record.ses_dkim follows.
data "aws_sesv2_email_identity" "domain" {
  email_identity = local.custom_domain
}

data "aws_iam_users" "project" {
  name_regex = "^${local.project_name}-"
}

locals {
  rebuild_dns_record_ids = { for record in data.cloudflare_dns_records.zone.result : "${record.type} ${record.name}" => record.id... }
  rebuild_queue_ids      = { for queue in data.cloudflare_queues.all.result : queue.queue_name => queue.queue_id... }
  rebuild_d1_ids         = { for database in data.cloudflare_d1_databases.all.result : database.name => database.uuid... }
  rebuild_rule_ids       = { for rule in data.cloudflare_email_routing_rules.zone.result : rule.name => rule.id... }
  rebuild_iam_users      = toset(data.aws_iam_users.project.names)
  rebuild_dkim_tokens    = data.aws_sesv2_email_identity.domain.dkim_signing_attributes[0].tokens

  # Import ID lists keyed by instance; an import is written only for a single match.
  rebuild_dns_records = {
    site              = { zone_ids = lookup(local.rebuild_dns_record_ids, "CNAME ${local.custom_domain}", []), enabled = local.custom_domain != null }
    sandbox           = { zone_ids = lookup(local.rebuild_dns_record_ids, "CNAME ${local.sandbox_domain}", []), enabled = local.sandbox_enabled }
    dmarc             = { zone_ids = lookup(local.rebuild_dns_record_ids, "TXT _dmarc.${local.custom_domain}", []), enabled = true }
    ses_mail_from_mx  = { zone_ids = lookup(local.rebuild_dns_record_ids, "MX mail.${local.custom_domain}", []), enabled = true }
    ses_mail_from_spf = { zone_ids = lookup(local.rebuild_dns_record_ids, "TXT mail.${local.custom_domain}", []), enabled = true }
  }
  rebuild_dns_imports = { for key, record in local.rebuild_dns_records : key => "${local.cloudflare_zone_id}/${record.zone_ids[0]}" if record.enabled && length(record.zone_ids) == 1 }

  rebuild_dkim_imports = {
    for index, token in local.rebuild_dkim_tokens : tostring(index) => {
      index = index
      id    = "${local.cloudflare_zone_id}/${local.rebuild_dns_record_ids["CNAME ${token}._domainkey.${local.custom_domain}"][0]}"
    } if length(lookup(local.rebuild_dns_record_ids, "CNAME ${token}._domainkey.${local.custom_domain}", [])) == 1
  }

  rebuild_queues = {
    contact_form                           = "${local.project_name}-contact-form"
    contact_form_dead_letter               = "${local.project_name}-contact-form-dlq"
    study_group_notify                     = "${local.project_name}-study-group-notify"
    study_group_notify_dead_letter         = "${local.project_name}-study-group-notify-dlq"
    contact_form_sandbox                   = "${local.project_name}-sandbox-contact-form"
    contact_form_sandbox_dead_letter       = "${local.project_name}-sandbox-contact-form-dlq"
    study_group_notify_sandbox             = "${local.project_name}-sandbox-study-group-notify"
    study_group_notify_sandbox_dead_letter = "${local.project_name}-sandbox-study-group-notify-dlq"
  }
  rebuild_queue_imports = {
    for key, name in local.rebuild_queues : key => "${local.cloudflare_account_id}/${local.rebuild_queue_ids[name][0]}"
    if length(lookup(local.rebuild_queue_ids, name, [])) == 1 && (local.sandbox_enabled || !strcontains(key, "sandbox"))
  }

  rebuild_rules = merge(
    {
      public_contact = "Forward ${local.public_contact_email} to the verified contact inbox"
      study_groups   = "Forward ${local.study_groups_email} to the verified contact inbox"
    },
    { for alias in local.public_contact_email_aliases : "alias ${alias}" => "Forward ${alias} to the verified contact inbox" },
  )
  rebuild_rule_imports = {
    for key, name in local.rebuild_rules : key => "${local.cloudflare_zone_id}/${local.rebuild_rule_ids[name][0]}"
    if length(lookup(local.rebuild_rule_ids, name, [])) == 1
  }

  rebuild_d1_name         = "${local.project_name}-study-group"
  rebuild_d1_sandbox_name = "${local.project_name}-sandbox-study-group"
  rebuild_sandbox         = local.sandbox_enabled ? { sandbox = true } : {}
}

# Cloudflare Pages: <account_id>/<project_name> and <account_id>/<project_name>/<domain_name>.
import {
  to = cloudflare_pages_project.site
  id = "${local.cloudflare_account_id}/${local.project_name}"
}

import {
  for_each = local.rebuild_sandbox
  to       = cloudflare_pages_project.sandbox[0]
  id       = "${local.cloudflare_account_id}/${local.project_name}-sandbox"
}

import {
  for_each = local.custom_domain == null ? {} : { custom = local.custom_domain }
  to       = cloudflare_pages_domain.custom[0]
  id       = "${local.cloudflare_account_id}/${local.project_name}/${each.value}"
}

import {
  for_each = local.rebuild_sandbox
  to       = cloudflare_pages_domain.sandbox[0]
  id       = "${local.cloudflare_account_id}/${local.project_name}-sandbox/${local.sandbox_domain}"
}

# DNS records: <zone_id>/<dns_record_id>, the record ID found by type and name.
import {
  for_each = { for key, id in local.rebuild_dns_imports : key => id if key == "site" }
  to       = cloudflare_dns_record.site[0]
  id       = each.value
}

import {
  for_each = { for key, id in local.rebuild_dns_imports : key => id if key == "sandbox" }
  to       = cloudflare_dns_record.sandbox[0]
  id       = each.value
}

import {
  for_each = { for key, id in local.rebuild_dns_imports : key => id if key == "dmarc" }
  to       = cloudflare_dns_record.dmarc
  id       = each.value
}

import {
  for_each = { for key, id in local.rebuild_dns_imports : key => id if key == "ses_mail_from_mx" }
  to       = cloudflare_dns_record.ses_mail_from_mx
  id       = each.value
}

import {
  for_each = { for key, id in local.rebuild_dns_imports : key => id if key == "ses_mail_from_spf" }
  to       = cloudflare_dns_record.ses_mail_from_spf
  id       = each.value
}

import {
  for_each = local.rebuild_dkim_imports
  to       = cloudflare_dns_record.ses_dkim[each.value.index]
  id       = each.value.id
}

# Queues: <account_id>/<queue_id>, the queue ID found by name.
import {
  for_each = { for key, id in local.rebuild_queue_imports : key => id if key == "contact_form" }
  to       = cloudflare_queue.contact_form
  id       = each.value
}

import {
  for_each = { for key, id in local.rebuild_queue_imports : key => id if key == "contact_form_dead_letter" }
  to       = cloudflare_queue.contact_form_dead_letter
  id       = each.value
}

import {
  for_each = { for key, id in local.rebuild_queue_imports : key => id if key == "study_group_notify" }
  to       = cloudflare_queue.study_group_notify
  id       = each.value
}

import {
  for_each = { for key, id in local.rebuild_queue_imports : key => id if key == "study_group_notify_dead_letter" }
  to       = cloudflare_queue.study_group_notify_dead_letter
  id       = each.value
}

import {
  for_each = { for key, id in local.rebuild_queue_imports : key => id if key == "contact_form_sandbox" }
  to       = cloudflare_queue.contact_form_sandbox[0]
  id       = each.value
}

import {
  for_each = { for key, id in local.rebuild_queue_imports : key => id if key == "contact_form_sandbox_dead_letter" }
  to       = cloudflare_queue.contact_form_sandbox_dead_letter[0]
  id       = each.value
}

import {
  for_each = { for key, id in local.rebuild_queue_imports : key => id if key == "study_group_notify_sandbox" }
  to       = cloudflare_queue.study_group_notify_sandbox[0]
  id       = each.value
}

import {
  for_each = { for key, id in local.rebuild_queue_imports : key => id if key == "study_group_notify_sandbox_dead_letter" }
  to       = cloudflare_queue.study_group_notify_sandbox_dead_letter[0]
  id       = each.value
}

# Email routing: settings by <zone_id>; rules by <zone_id>/<rule_identifier>, the rule found by name.
import {
  to = cloudflare_email_routing_settings.domain
  id = local.cloudflare_zone_id
}

import {
  for_each = { for key, id in local.rebuild_rule_imports : key => id if key == "public_contact" }
  to       = cloudflare_email_routing_rule.public_contact
  id       = each.value
}

import {
  for_each = { for key, id in local.rebuild_rule_imports : key => id if key == "study_groups" }
  to       = cloudflare_email_routing_rule.study_groups
  id       = each.value
}

import {
  for_each = { for key, id in local.rebuild_rule_imports : trimprefix(key, "alias ") => id if startswith(key, "alias ") }
  to       = cloudflare_email_routing_rule.public_contact_alias[each.key]
  id       = each.value
}

# D1: <account_id>/<database_id>, the database found by name.
import {
  for_each = length(lookup(local.rebuild_d1_ids, local.rebuild_d1_name, [])) == 1 ? { production = local.rebuild_d1_ids[local.rebuild_d1_name][0] } : {}
  to       = cloudflare_d1_database.study_group
  id       = "${local.cloudflare_account_id}/${each.value}"
}

import {
  for_each = local.sandbox_enabled && length(lookup(local.rebuild_d1_ids, local.rebuild_d1_sandbox_name, [])) == 1 ? { sandbox = local.rebuild_d1_ids[local.rebuild_d1_sandbox_name][0] } : {}
  to       = cloudflare_d1_database.study_group_sandbox[0]
  id       = "${local.cloudflare_account_id}/${each.value}"
}

# R2: <account_id>/<bucket_name>/<jurisdiction>.
import {
  to = cloudflare_r2_bucket.study_group_icons
  id = "${local.cloudflare_account_id}/${local.project_name}-study-group-icons/default"
}

import {
  for_each = local.rebuild_sandbox
  to       = cloudflare_r2_bucket.study_group_icons_sandbox[0]
  id       = "${local.cloudflare_account_id}/${local.project_name}-sandbox-study-group-icons/default"
}

# IAM: users by name, user policies by <user>:<policy>; each only when the user exists.
import {
  for_each = setintersection(local.rebuild_iam_users, ["${local.project_name}-gmail-smtp"])
  to       = aws_iam_user.gmail_smtp
  id       = each.value
}

import {
  for_each = setintersection(local.rebuild_iam_users, ["${local.project_name}-gmail-smtp"])
  to       = aws_iam_user_policy.gmail_smtp
  id       = "${each.value}:${local.project_name}-gmail-smtp"
}

import {
  for_each = setintersection(local.rebuild_iam_users, ["${local.project_name}-study-group-mailer"])
  to       = aws_iam_user.study_group_mailer
  id       = each.value
}

import {
  for_each = setintersection(local.rebuild_iam_users, ["${local.project_name}-study-group-mailer"])
  to       = aws_iam_user_policy.study_group_mailer
  id       = "${each.value}:${each.value}"
}

import {
  for_each = local.sandbox_enabled ? setintersection(local.rebuild_iam_users, ["${local.project_name}-sandbox-study-group-mailer"]) : toset([])
  to       = aws_iam_user.study_group_mailer_sandbox[0]
  id       = each.value
}

import {
  for_each = local.sandbox_enabled ? setintersection(local.rebuild_iam_users, ["${local.project_name}-sandbox-study-group-mailer"]) : toset([])
  to       = aws_iam_user_policy.study_group_mailer_sandbox[0]
  id       = "${each.value}:${each.value}"
}

# Sentry: <organization>/<slug>.
import {
  to = sentry_team.fbrissi_dev
  id = "${local.sentry_organization}/fbrissi-dev"
}

import {
  to = sentry_project.fbrissi_dev
  id = "${local.sentry_organization}/fbrissi-dev"
}

# GitHub Actions variables: <repository>:<variable_name>.
import {
  to = github_actions_variable.turnstile_site_key
  id = "${local.github_repository}:NEXT_PUBLIC_TURNSTILE_SITE_KEY"
}

import {
  to = github_actions_variable.turnstile_site_key_legacy
  id = "${local.github_repository}:VITE_TURNSTILE_SITE_KEY"
}
