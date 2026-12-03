variable "use_localstack" {
  description = "Toggle between zero-cost LocalStack (true) and real AWS (false)."
  type        = bool
  default     = true
}

variable "localstack_endpoint" {
  description = "LocalStack gateway URL when use_localstack is true."
  type        = string
  default     = "http://localhost:4566"

  validation {
    condition     = can(regex("^https?://(localhost|127\\.0\\.0\\.1)(:[0-9]+)?$", var.localstack_endpoint))
    error_message = "localstack_endpoint must point to localhost or 127.0.0.1."
  }
}

variable "aws_region" {
  description = "AWS region for all regional resources."
  type        = string
  default     = "eu-central-1"

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]$", var.aws_region))
    error_message = "aws_region must be a valid AWS region identifier (e.g., eu-central-1)."
  }
}

variable "project_name" {
  description = "Short prefix for naming and tagging resources."
  type        = string
  default     = "aws-lab"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,20}$", var.project_name))
    error_message = "project_name must be 3-20 lowercase alphanumeric characters or hyphens."
  }
}

variable "environment" {
  description = "Deployment environment label."
  type        = string
  default     = "sandbox"

  validation {
    condition     = contains(["sandbox", "dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: sandbox, dev, staging, prod."
  }
}

variable "github_org" {
  description = "GitHub username or organization allowed to assume OIDC roles (never use wildcard *)."
  type        = string
  default     = "lockum"

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9-]{0,38}$", var.github_org))
    error_message = "github_org must be a valid GitHub username or organization name (no wildcards)."
  }
}

variable "github_repo" {
  description = "Exact GitHub repository name allowed to assume OIDC roles (never use wildcard *)."
  type        = string
  default     = "AWS-Lab"

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]{1,100}$", var.github_repo))
    error_message = "github_repo must be a valid GitHub repository name (no wildcards)."
  }
}

variable "protected_branch" {
  description = "Protected Git branch allowed to assume the Apply role."
  type        = string
  default     = "main"

  validation {
    condition     = can(regex("^[A-Za-z0-9._/-]{1,64}$", var.protected_branch))
    error_message = "protected_branch must be a valid branch name."
  }
}

variable "github_environment_name" {
  description = "Protected GitHub Actions Environment (with manual approval gates) allowed to assume the Apply role."
  type        = string
  default     = "production"

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]{1,64}$", var.github_environment_name))
    error_message = "github_environment_name must be a valid GitHub environment name."
  }
}

variable "kms_deletion_window_days" {
  description = "Waiting period (7-30 days) before permanent KMS CMK deletion (use 30 in prod)."
  type        = number
  default     = 7

  validation {
    condition     = var.kms_deletion_window_days >= 7 && var.kms_deletion_window_days <= 30
    error_message = "kms_deletion_window_days must be between 7 and 30."
  }
}
