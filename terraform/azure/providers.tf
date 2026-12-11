# -----------------------------------------------------------------------------
# providers.tf - Terraform + provider versions (Azure)
#
# Versions follow the class guide (terraform-azure-webapp-guide.md):
#   Terraform >= 1.6, azurerm ~> 4.0, random ~> 3.6
# -----------------------------------------------------------------------------

terraform {
  required_version = ">= 1.6"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # State is stored locally (terraform.tfstate.d/<workspace>/), one file per
  # workspace (dev / prod). For a team project you would use a remote backend,
  # e.g. an Azure Storage container:
  # backend "azurerm" { ... }
}

provider "azurerm" {
  # azurerm 4.x requires a subscription ID. Instead of hard-coding it here,
  # it comes from the ARM_SUBSCRIPTION_ID environment variable:
  #   PowerShell: $env:ARM_SUBSCRIPTION_ID = (az account show --query id -o tsv)
  #   bash/zsh:   export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
  features {}

  # Azure for Students fix: by default the provider tries to register ~40
  # Azure resource providers (HDInsight, Databricks, etc.) before doing
  # anything. Student subscriptions aren't allowed to do that, so `plan`
  # failed with "403 AuthorizationFailed ... register/action". FitTrack only
  # uses Microsoft.Web, Microsoft.Insights, Microsoft.OperationalInsights and
  # Microsoft.Storage, which are already registered, so registration is skipped.
  resource_provider_registrations = "none"
}
