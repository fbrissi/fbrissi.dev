# Outputs for reference
output "pages_project_subdomain" {
  description = "Cloudflare Pages project subdomain"
  value       = cloudflare_pages_project.site.subdomain
}

output "pages_project_domains" {
  description = "All domains associated with the Pages project"
  value       = cloudflare_pages_project.site.domains
}

output "custom_domain" {
  description = "Custom domain (if configured)"
  value       = local.custom_domain
}

output "contact_form_queue_name" {
  description = "Contact form queue name"
  value       = cloudflare_queue.contact_form.queue_name
}

output "study_group_notify_queue_name" {
  description = "Study group notifications queue name"
  value       = cloudflare_queue.study_group_notify.queue_name
}

output "turnstile_site_key" {
  description = "Turnstile site key (public)"
  value       = local.turnstile_site_key
}

output "contact_form_api_url" {
  description = "Contact form API endpoint"
  value       = "https://${local.custom_domain}/api/contact"
}

output "study_group_database_id" {
  description = "Study group D1 database ID"
  value       = cloudflare_d1_database.study_group.id
}

output "study_group_sandbox_database_id" {
  description = "Sandbox study group D1 database ID"
  value       = one(cloudflare_d1_database.study_group_sandbox[*].id)
}
