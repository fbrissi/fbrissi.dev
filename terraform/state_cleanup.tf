# The HCP Terraform state was copied to S3 as is. These objects hold a secret value in that state and are no longer in
# the configuration (README, "Moved out of Terraform"): forget them without destroying them, so the live objects keep
# working and the next apply drops their values from the state. Delete this file after that apply.

removed {
  from = aws_iam_access_key.gmail_smtp

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_iam_access_key.study_group_mailer

  lifecycle {
    destroy = false
  }
}

removed {
  from = cloudflare_account_token.deploy

  lifecycle {
    destroy = false
  }
}

removed {
  from = cloudflare_turnstile_widget.contact_form

  lifecycle {
    destroy = false
  }
}

removed {
  from = github_actions_secret.cloudflare_deploy_api_token

  lifecycle {
    destroy = false
  }
}

removed {
  from = github_actions_secret.google_oauth_client_id

  lifecycle {
    destroy = false
  }
}

removed {
  from = github_actions_secret.google_oauth_client_secret

  lifecycle {
    destroy = false
  }
}

removed {
  from = github_actions_secret.study_group_platform_admin_emails

  lifecycle {
    destroy = false
  }
}

removed {
  from = github_actions_secret.study_group_ses_access_key_id

  lifecycle {
    destroy = false
  }
}

removed {
  from = github_actions_secret.study_group_ses_secret_access_key

  lifecycle {
    destroy = false
  }
}

removed {
  from = github_actions_secret.study_group_unsubscribe_secret

  lifecycle {
    destroy = false
  }
}

removed {
  from = github_actions_secret.turnstile_secret_key

  lifecycle {
    destroy = false
  }
}

removed {
  from = github_actions_variable.sentry_dsn

  lifecycle {
    destroy = false
  }
}

removed {
  from = random_password.study_group_unsubscribe_secret

  lifecycle {
    destroy = false
  }
}

removed {
  from = sentry_key.production

  lifecycle {
    destroy = false
  }
}
