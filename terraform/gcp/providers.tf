# -----------------------------------------------------------------------------
# providers.tf - Google Cloud (written for the assignment, NOT deployed)
# -----------------------------------------------------------------------------

terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }
}

provider "google" {
  # Credentials come from `gcloud auth application-default login`.
  project = var.project_id
  region  = var.region
}
