# -----------------------------------------------------------------------------
# main.tf - FitTrack on Azure App Service (Linux, Node 22)
#
# Architecture (one copy per environment):
#
#   Resource Group  rg-fittrack-<env>
#     ├─ Log Analytics workspace   law-fittrack-<env>    (where logs are stored)
#     ├─ Application Insights      appi-fittrack-<env>   (app monitoring -> law)
#     ├─ App Service plan (Linux)  asp-fittrack-<env>    (the VM size / price tier)
#     ├─ Linux Web App             app-fittrack-<env>-xxxxx  (runs server.js)
#     └─ Storage account           stfittrack<env>xxxxx  (backups / future user data)
#
# Naming pattern from the class guide: <abbr>-<project>-<environment>.
# Names that must be unique across all of Azure get a random 5-char suffix.
#
# Dev and prod use the SAME code. They are separated by:
#   1. Terraform workspaces (separate state file per environment)
#   2. .tfvars files (different SKU, etc.)
# A precondition stops you from applying prod.tfvars in the dev workspace.
#
# Databases: the class guide has optional Azure SQL / PostgreSQL. FitTrack
# doesn't need one (the calculations are stateless and the daily log is
# kept in the user's browser), so I left them out to save credit.
# -----------------------------------------------------------------------------

locals {
  # e.g. "fittrack-dev"
  name_base = "${var.project}-${var.environment}"

  # F1 (free) does not support "Always On"; any paid tier does.
  always_on = var.app_service_sku != "F1"

  common_tags = merge({
    project     = var.project
    environment = var.environment
    managed_by  = "terraform"
  }, var.tags)
}

# Random suffix for globally-unique names (web app URL, storage account).
resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

# ---------------------------------------------------------------------------
# Resource group: the container for everything. Deleting it deletes it all.
# ---------------------------------------------------------------------------
resource "azurerm_resource_group" "rg" {
  name     = "rg-${local.name_base}"
  location = var.location
  tags     = local.common_tags

  lifecycle {
    # Safety check: the workspace you're in must match the environment in the
    # .tfvars file. Prevents "terraform apply -var-file=prod.tfvars" while in
    # the dev workspace, which would overwrite dev's state with prod resources.
    precondition {
      condition     = terraform.workspace == var.environment
      error_message = "Workspace and environment do not match: you are in workspace '${terraform.workspace}' but environment = '${var.environment}'. Run: terraform workspace select ${var.environment}"
    }
  }
}

# ---------------------------------------------------------------------------
# Monitoring: Log Analytics stores logs, Application Insights collects
# request rates, response times, failures and exceptions from the app.
# ---------------------------------------------------------------------------
resource "azurerm_log_analytics_workspace" "law" {
  name                = "law-${local.name_base}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days
  tags                = local.common_tags
}

resource "azurerm_application_insights" "appi" {
  name                = "appi-${local.name_base}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  workspace_id        = azurerm_log_analytics_workspace.law.id
  application_type    = "Node.JS"
  tags                = local.common_tags
}

# ---------------------------------------------------------------------------
# App Service plan: the compute the web app runs on.
#   dev  -> F1 (free, shared, sleeps when idle)
#   prod -> B1 (dedicated, Always On, billed hourly against credit)
# ---------------------------------------------------------------------------
resource "azurerm_service_plan" "asp" {
  name                = "asp-${local.name_base}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  os_type             = "Linux"
  sku_name            = var.app_service_sku
  tags                = local.common_tags
}

# ---------------------------------------------------------------------------
# The web app itself. Code is deployed separately with
# `az webapp deploy` (see scripts/deploy-azure.*). Terraform builds the
# infrastructure, the CLI ships the code.
# ---------------------------------------------------------------------------
resource "azurerm_linux_web_app" "app" {
  name                = "app-${local.name_base}-${random_string.suffix.result}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  service_plan_id     = azurerm_service_plan.asp.id
  https_only          = true # redirect http:// -> https://
  tags                = local.common_tags

  site_config {
    always_on           = local.always_on
    app_command_line    = "node server.js"
    ftps_state          = "Disabled" # no FTP uploads; deploy via az CLI only
    minimum_tls_version = "1.2"

    application_stack {
      node_version = var.node_version
    }
  }

  # These become environment variables inside the app (process.env.X).
  app_settings = {
    ENVIRONMENT                           = var.environment
    APPLICATIONINSIGHTS_CONNECTION_STRING = azurerm_application_insights.appi.connection_string

    # The app has zero npm dependencies, so there's nothing to build on deploy.
    # Skipping the build makes deployments faster and more reliable.
    SCM_DO_BUILD_DURING_DEPLOYMENT = "false"
  }

  logs {
    http_logs {
      file_system {
        retention_in_days = 7
        retention_in_mb   = 35
      }
    }
    application_logs {
      file_system_level = "Information"
    }
  }
}

# ---------------------------------------------------------------------------
# Storage account (part of the class guide's standard environment).
# FitTrack doesn't need it yet; it's ready for a future feature such as
# exporting/backing up user logs. LRS = cheapest redundancy (3 copies in one
# datacenter). Public blob access is turned off.
# Name rules: 3-24 chars, lowercase letters + numbers only, globally unique.
# ---------------------------------------------------------------------------
resource "azurerm_storage_account" "st" {
  name                            = "st${var.project}${var.environment}${random_string.suffix.result}"
  resource_group_name             = azurerm_resource_group.rg.name
  location                        = azurerm_resource_group.rg.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  tags                            = local.common_tags
}
