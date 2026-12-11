variable "project" {
  description = "Short project name used in resource names."
  type        = string
  default     = "fittrack"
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
  description = "AWS region, e.g. us-east-2 (Ohio) is close to the central US."
  type        = string
  default     = "us-east-2"
}

variable "instance_type" {
  description = "EC2 size. t3.micro is free-tier eligible (like Azure F1); t3.small for prod (like B1)."
  type        = string
  default     = "t3.micro"
}

variable "environment_type" {
  description = "SingleInstance (1 VM, no load balancer, cheapest) or LoadBalanced (ALB + auto scaling)."
  type        = string
  default     = "SingleInstance"

  validation {
    condition     = contains(["SingleInstance", "LoadBalanced"], var.environment_type)
    error_message = "environment_type must be SingleInstance or LoadBalanced."
  }
}

variable "max_instances" {
  description = "Upper limit for auto scaling (LoadBalanced only)."
  type        = number
  default     = 2
}

variable "log_retention_days" {
  description = "CloudWatch Logs retention (equivalent of Azure Log Analytics retention)."
  type        = number
  default     = 30
}
