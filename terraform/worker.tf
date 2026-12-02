# Queue consumed asynchronously by the email delivery Worker.
resource "cloudflare_queue" "contact_form" {
  account_id = local.cloudflare_account_id
  queue_name = "${local.project_name}-contact-form"
}

resource "cloudflare_queue" "contact_form_sandbox" {
  count      = local.sandbox_count
  account_id = local.cloudflare_account_id
  queue_name = "${local.project_name}-sandbox-contact-form"
}

# Receive contact submissions whose delivery exhausted the consumer retries.
resource "cloudflare_queue" "contact_form_dead_letter" {
  account_id = local.cloudflare_account_id
  queue_name = "${local.project_name}-contact-form-dlq"
}

resource "cloudflare_queue" "contact_form_sandbox_dead_letter" {
  count      = local.sandbox_count
  account_id = local.cloudflare_account_id
  queue_name = "${local.project_name}-sandbox-contact-form-dlq"
}

# Study group email notifications: the API Worker queues outbox row IDs and the mailer Worker sends them through SES.
resource "cloudflare_queue" "study_group_notify" {
  account_id = local.cloudflare_account_id
  queue_name = "${local.project_name}-study-group-notify"
}

resource "cloudflare_queue" "study_group_notify_sandbox" {
  count      = local.sandbox_count
  account_id = local.cloudflare_account_id
  queue_name = "${local.project_name}-sandbox-study-group-notify"
}

# Receive notifications whose delivery exhausted the mailer retries.
resource "cloudflare_queue" "study_group_notify_dead_letter" {
  account_id = local.cloudflare_account_id
  queue_name = "${local.project_name}-study-group-notify-dlq"
}

resource "cloudflare_queue" "study_group_notify_sandbox_dead_letter" {
  count      = local.sandbox_count
  account_id = local.cloudflare_account_id
  queue_name = "${local.project_name}-sandbox-study-group-notify-dlq"
}

# Turnstile Widget (anti-spam)
resource "cloudflare_turnstile_widget" "contact_form" {
  account_id = local.cloudflare_account_id
  name       = "${local.project_name}-contact-form"
  domains    = concat([local.custom_domain, "www.${local.custom_domain}"], local.sandbox_enabled ? [local.sandbox_domain] : [])
  mode       = "managed"

  lifecycle {
    create_before_destroy = true
  }
}

# Email Routing was enabled manually; the imports adopt the zone setting and the catch-all rule.
import {
  to = cloudflare_email_routing_dns.domain
  id = local.cloudflare_zone_id
}

resource "cloudflare_email_routing_dns" "domain" {
  zone_id = local.cloudflare_zone_id
}

import {
  to = cloudflare_email_routing_catch_all.drop
  id = local.cloudflare_zone_id
}

resource "cloudflare_email_routing_catch_all" "drop" {
  zone_id    = local.cloudflare_zone_id
  name       = "Drop unknown addresses"
  enabled    = true
  matchers   = [{ type = "all" }]
  actions    = [{ type = "drop" }]
  depends_on = [cloudflare_email_routing_dns.domain]
}

# Plus addressing (name+tag@): mail to a subaddress matches the rule of its base address.
resource "cloudflare_email_routing_settings" "domain" {
  zone_id            = local.cloudflare_zone_id
  support_subaddress = true
  depends_on         = [cloudflare_email_routing_dns.domain]
}

# Public contact address forwarded through Cloudflare Email Routing.
resource "cloudflare_email_routing_rule" "public_contact" {
  zone_id = local.cloudflare_zone_id
  name    = "Forward ${local.public_contact_email} to the verified contact inbox"
  enabled = true

  matchers = [{
    type  = "literal"
    field = "to"
    value = local.public_contact_email
  }]

  actions = [{
    type  = "forward"
    value = [local.contact_email_to]
  }]

  depends_on = [cloudflare_email_routing_dns.domain]
}

# The study groups address (groups@) forwards to the same verified inbox, apart from the contact aliases.
resource "cloudflare_email_routing_rule" "study_groups" {
  zone_id = local.cloudflare_zone_id
  name    = "Forward ${local.study_groups_email} to the verified contact inbox"
  enabled = true

  matchers = [{
    type  = "literal"
    field = "to"
    value = local.study_groups_email
  }]

  actions = [{
    type  = "forward"
    value = [local.contact_email_to]
  }]

  depends_on = [cloudflare_email_routing_dns.domain]
}

# Alias addresses (e.g. contato@) forward to the same verified inbox.
resource "cloudflare_email_routing_rule" "public_contact_alias" {
  for_each = toset(local.public_contact_email_aliases)

  zone_id = local.cloudflare_zone_id
  name    = "Forward ${each.value} to the verified contact inbox"
  enabled = true

  matchers = [{
    type  = "literal"
    field = "to"
    value = each.value
  }]

  actions = [{
    type  = "forward"
    value = [local.contact_email_to]
  }]

  depends_on = [cloudflare_email_routing_dns.domain]
}

# Every sender is aligned (SES for Gmail and Spark, Cloudflare for the contact form), so unaligned mail is rejected.
# Aggregate reports go to Cloudflare DMARC Management (the rua address it generated) to catch a sender that falls out of
# alignment; see the README for the dashboard.
resource "cloudflare_dns_record" "dmarc" {
  zone_id = local.cloudflare_zone_id
  name    = "_dmarc"
  type    = "TXT"
  content = "\"v=DMARC1; p=reject; rua=mailto:dc890eea48ad42278f6dee56fad40f9d@dmarc-reports.cloudflare.net\""
  ttl     = 1
}
