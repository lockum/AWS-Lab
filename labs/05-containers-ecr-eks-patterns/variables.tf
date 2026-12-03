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

variable "k8s_namespace" {
  description = "Kubernetes namespace allowed to assume the workload IAM roles."
  type        = string
  default     = "platform"

  validation {
    condition     = can(regex("^[a-z0-9-]{2,63}$", var.k8s_namespace))
    error_message = "k8s_namespace must be a valid RFC 1123 Kubernetes namespace."
  }
}

variable "k8s_service_account" {
  description = "Exact Kubernetes ServiceAccount allowed to assume the workload IAM roles."
  type        = string
  default     = "payments-api"

  validation {
    condition     = can(regex("^[a-z0-9-]{2,63}$", var.k8s_service_account))
    error_message = "k8s_service_account must be a valid Kubernetes ServiceAccount name."
  }
}

variable "deploy_eks_control_plane" {
  description = "Paid AWS guard ($0.10/hr in real AWS; Pro-only in LocalStack). Keep false for zero-cost labs."
  type        = bool
  default     = false
}

variable "eks_private_subnet_ids" {
  description = "Private App Subnet IDs (from Lab 01) used only when deploy_eks_control_plane = true."
  type        = list(string)
  default     = []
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
