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

variable "availability_zones" {
  description = "Three Availability Zones for production High Availability."
  type        = list(string)
  default     = ["eu-central-1a", "eu-central-1b", "eu-central-1c"]

  validation {
    condition     = length(var.availability_zones) == 3
    error_message = "Provide exactly 3 availability zones."
  }
}

variable "workload_vpc_cidr" {
  description = "CIDR block for the 3-Tier Workload VPC (must not overlap with Shared VPC or On-Prem)."
  type        = string
  default     = "10.30.0.0/16"
}

variable "shared_vpc_cidr" {
  description = "CIDR block for the Shared Services Hub VPC (Argo CD, Vault, DNS)."
  type        = string
  default     = "10.40.0.0/16"
}

variable "onprem_cidr" {
  description = "On-Premises Data Center CIDR block (for hybrid VPN routing)."
  type        = string
  default     = "192.168.0.0/16"
}

variable "onprem_router_public_ip" {
  description = "Public IPv4 of your On-Premises firewall/router (Customer Gateway)."
  type        = string
  default     = "198.51.100.10"
}

variable "private_dns_zone" {
  description = "Split-horizon internal Route 53 domain shared across VPCs."
  type        = string
  default     = "internal.aws-lab.local"
}

variable "acm_certificate_arn" {
  description = "ACM TLS certificate ARN for HTTPS 443 ALB listener in real AWS."
  type        = string
  default     = "arn:aws:acm:eu-central-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
}

variable "kms_deletion_window_days" {
  description = "Waiting period (7-30 days) before permanent KMS CMK deletion."
  type        = number
  default     = 7

  validation {
    condition     = var.kms_deletion_window_days >= 7 && var.kms_deletion_window_days <= 30
    error_message = "kms_deletion_window_days must be between 7 and 30."
  }
}
