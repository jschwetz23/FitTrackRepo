# -----------------------------------------------------------------------------
# variables.tf - inputs. Values for each environment live in
# environments/dev.tfvars and environments/prod.tfvars.
# -----------------------------------------------------------------------------

variable "project" {
  description = "Short project name used in every resource name (3-10 lowercase letters/numbers)."
  type        = string
  default     = "fittrack"

  validation {
    condition     = can(regex("^[a-z0-9]{3,10}$", var.project))
    error_message = "project must be 3-10 lowercase letters or numbers (storage account names don't allow dashes or capitals)."
  }
}

variable "environment" {
  description = "Deployment environment. Must match the Terraform workspace (dev or prod)."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be 'dev' or 'prod'."
  }
}

variable "location" {
  description = "Azure region (short name, e.g. eastus2). Azure for Students only allows certain regions, so check the 'Allowed resource deployment regions' policy in the portal."
  type        = string
}

variable "app_service_sku" {
  description = "App Service plan SKU. F1 = free (dev), B1 = Basic, billed hourly (prod)."
  type        = string
  default     = "F1"

  validation {
    condition     = contains(["F1", "B1", "B2", "S1"], var.app_service_sku)
    error_message = "app_service_sku must be one of F1, B1, B2, S1."
  }
}

variable "node_version" {
  description = "Node.js runtime for the Linux web app."
  type        = string
  default     = "22-lts"
}

variable "log_retention_days" {
  description = "How many days Log Analytics keeps logs."
  type        = number
  default     = 30
}

variable "tags" {
  description = "Extra tags added to every resource."
  type        = map(string)
  default     = {}
}
