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

variable "vpc_cidr" {
  description = "CIDR block for the 3-AZ production-grade VPC."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block."
  }
}

variable "availability_zones" {
  description = "Three Availability Zones for production High Availability (survives full AZ failure + quorum)."
  type        = list(string)
  default     = ["eu-central-1a", "eu-central-1b", "eu-central-1c"]

  validation {
    condition     = length(var.availability_zones) == 3
    error_message = "Production HA requires exactly 3 availability zones."
  }
}

variable "private_app_subnet_cidrs" {
  description = "CIDR blocks for Private App/Compute subnets (EKS nodes, EC2, Lambdas) across 3 AZs."
  type        = list(string)
  default     = ["10.20.11.0/24", "10.20.12.0/24", "10.20.13.0/24"]

  validation {
    condition     = length(var.private_app_subnet_cidrs) == 3
    error_message = "Provide exactly 3 private app subnet CIDRs (one per AZ)."
  }
}

variable "private_data_subnet_cidrs" {
  description = "CIDR blocks for Isolated Data subnets (RDS, ElastiCache) across 3 AZs — zero internet route."
  type        = list(string)
  default     = ["10.20.21.0/24", "10.20.22.0/24", "10.20.23.0/24"]

  validation {
    condition     = length(var.private_data_subnet_cidrs) == 3
    error_message = "Provide exactly 3 private data subnet CIDRs (one per AZ)."
  }
}

variable "flow_log_retention_days" {
  description = "CloudWatch Logs retention period (in days) for VPC Flow Logs."
  type        = number
  default     = 30

  validation {
    condition     = contains([7, 14, 30, 60, 90, 180, 365], var.flow_log_retention_days)
    error_message = "flow_log_retention_days must be a valid CloudWatch Logs retention value."
  }
}

variable "kms_deletion_window_days" {
  description = "Waiting period (7-30 days) before permanent KMS key deletion (use 30 in prod)."
  type        = number
  default     = 7

  validation {
    condition     = var.kms_deletion_window_days >= 7 && var.kms_deletion_window_days <= 30
    error_message = "kms_deletion_window_days must be between 7 and 30."
  }
}
