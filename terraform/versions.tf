terraform {
  required_version = "~> 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
    github = {
      source  = "integrations/github"
      version = "~> 6.0"
    }
    sentry = {
      source  = "jianyuan/sentry"
      version = "~> 0.15"
    }
  }

  # Partial configuration: the Terraform workflow (.github/workflows/terraform.yml) passes the bucket, key, region,
  # encryption and lock settings.
  backend "s3" {}
}

# Credentials come from the environment: the Terraform workflow assumes its plan or apply role through GitHub OIDC; no
# AWS key is stored. See terraform/README.md.
provider "aws" {
  region              = local.aws_region
  allowed_account_ids = [local.aws_account_id]

  default_tags {
    tags = local.aws_tags
  }
}

provider "cloudflare" {
  api_token = var.CLOUDFLARE_API_TOKEN
}

# The token of an internal integration of the oliblish Sentry organization (team and project read & write); see the
# root README, "GitHub Secrets and Variables".
provider "sentry" {
  token = var.SENTRY_AUTH_TOKEN
}

provider "github" {
  owner = local.github_owner

  app_auth {
    id              = var.GITHUB_APP_ID
    installation_id = var.GITHUB_APP_INSTALLATION_ID
    pem_file        = var.GITHUB_APP_PEM_FILE
  }
}
