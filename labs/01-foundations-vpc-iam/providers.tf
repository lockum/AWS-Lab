provider "aws" {
  region = var.aws_region

  # LocalStack dummy credentials are ONLY used when var.use_localstack is true.
  # Against real AWS (use_localstack = false), Terraform uses your environment
  # (AWS SSO / OIDC / STS temporary credentials) — never static keys in code.
  access_key = var.use_localstack ? "test" : null
  secret_key = var.use_localstack ? "test" : null

  skip_credentials_validation = var.use_localstack
  skip_metadata_api_check     = var.use_localstack
  skip_requesting_account_id  = var.use_localstack
  s3_use_path_style           = var.use_localstack

  dynamic "endpoints" {
    for_each = var.use_localstack ? [1] : []
    content {
      ec2            = var.localstack_endpoint
      iam            = var.localstack_endpoint
      sts            = var.localstack_endpoint
      kms            = var.localstack_endpoint
      logs           = var.localstack_endpoint
      s3             = var.localstack_endpoint
      secretsmanager = var.localstack_endpoint
    }
  }

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      Lab         = "01-foundations-vpc-iam"
      ManagedBy   = "terraform"
    }
  }
}
