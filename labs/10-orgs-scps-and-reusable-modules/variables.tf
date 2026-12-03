variable "use_localstack" {
  description = "Toggle between zero-cost LocalStack (true) and real AWS (false)."
  type        = bool
  default     = true
}

variable "localstack_endpoint" {
  description = "LocalStack gateway URL when use_localstack is true."
  type        = string
  default     = "http://localhost:4566"
}

variable "aws_region" {
  description = "Approved primary AWS region enforced by Region-Lock SCP."
  type        = string
  default     = "eu-central-1"
}

variable "project_name" {
  description = "Short prefix for naming and tagging resources."
  type        = string
  default     = "aws-lab"
}

variable "environment" {
  description = "Deployment environment label."
  type        = string
  default     = "sandbox"
}
