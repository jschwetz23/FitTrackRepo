variable "project" {
  description = "Short app name used in resource names/labels."
  type        = string
  default     = "fittrack"
}

variable "project_id" {
  description = "GCP project ID. Use a DIFFERENT project for dev and prod (see main.tf: one App Engine app per project)."
  type        = string
}

variable "environment" {
  description = "dev or prod. Must match the Terraform workspace."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be 'dev' or 'prod'."
  }
}

variable "region" {
  description = "Region for the storage bucket, e.g. us-central1 (Iowa)."
  type        = string
  default     = "us-central1"
}

variable "app_engine_location" {
  description = "App Engine location. NOTE: App Engine uses 'us-central' (no 1) for Iowa. It can never be changed after creation."
  type        = string
  default     = "us-central"
}

variable "instance_class" {
  description = "App Engine standard instance class. F1 is in the free quota (like Azure F1); F2 has more CPU/RAM."
  type        = string
  default     = "F1"
}

variable "min_instances" {
  description = "0 = scale to zero when idle (free, but slow first request). 1 = always warm (like Azure Always On)."
  type        = number
  default     = 0
}

variable "max_instances" {
  description = "Auto scaling upper limit; also caps cost."
  type        = number
  default     = 1
}
