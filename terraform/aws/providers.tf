# -----------------------------------------------------------------------------
# providers.tf - AWS (written for the assignment, NOT deployed)
# -----------------------------------------------------------------------------

terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    # "archive" zips the app folder, so Terraform deploys the code too
    # (unlike Azure, where I used `az webapp deploy`).
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }
}

provider "aws" {
  # Credentials come from `aws configure` or the AWS_ACCESS_KEY_ID /
  # AWS_SECRET_ACCESS_KEY environment variables. Never hard-code them here.
  region = var.region

  # Tags applied automatically to every AWS resource.
  default_tags {
    tags = {
      project     = var.project
      environment = var.environment
      managed_by  = "terraform"
    }
  }
}
