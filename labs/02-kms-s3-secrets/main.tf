data "aws_caller_identity" "current" {}

locals {
  name_prefix = "${var.project_name}-${var.environment}"
  account_id  = var.use_localstack ? "000000000000" : data.aws_caller_identity.current.account_id
}

# =============================================================================
# 1. Dedicated S3 Access Logs Bucket (Hardened, KMS-Encrypted, Versioned)
# =============================================================================
resource "aws_s3_bucket" "access_logs" {
  bucket        = "${local.name_prefix}-s3-access-logs-${local.account_id}"
  force_destroy = var.environment == "sandbox"

  tags = {
    Name = "${local.name_prefix}-s3-access-logs"
    Role = "audit-access-logs"
  }
}

resource "aws_s3_bucket_public_access_block" "access_logs" {
  bucket = aws_s3_bucket.access_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "access_logs" {
  bucket = aws_s3_bucket.access_logs.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "access_logs" {
  bucket = aws_s3_bucket.access_logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.storage.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "access_logs" {
  bucket = aws_s3_bucket.access_logs.id

  rule {
    id     = "expire-old-access-logs"
    status = "Enabled"

    filter {}

    expiration {
      days = var.s3_noncurrent_expiration_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

data "aws_iam_policy_document" "access_logs_bucket_policy" {
  statement {
    sid    = "EnforceTLSOnly"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:*"]

    resources = [
      aws_s3_bucket.access_logs.arn,
      "${aws_s3_bucket.access_logs.arn}/*"
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid    = "AllowS3ServerAccessLogDelivery"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["logging.s3.amazonaws.com"]
    }

    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.access_logs.arn}/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_s3_bucket_policy" "access_logs" {
  bucket = aws_s3_bucket.access_logs.id
  policy = data.aws_iam_policy_document.access_logs_bucket_policy.json
}

# =============================================================================
# 2. Primary Hardened S3 Data Bucket (5-Point Production Security)
#    1) Block Public Access (all 4 flags)
#    2) SSE-KMS with CMK + S3 Bucket Key (saves ~99% KMS API calls)
#    3) Versioning enabled (ransomware / accidental delete protection)
#    4) Bucket Policy enforcing TLS + mandatory KMS encryption header
#    5) Server Access Logging + Lifecycle Rules
# =============================================================================
resource "aws_s3_bucket" "secure_data" {
  bucket        = "${local.name_prefix}-secure-data-${local.account_id}"
  force_destroy = var.environment == "sandbox"

  tags = {
    Name = "${local.name_prefix}-secure-data"
    Tier = "confidential"
  }
}

resource "aws_s3_bucket_public_access_block" "secure_data" {
  bucket = aws_s3_bucket.secure_data.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "secure_data" {
  bucket = aws_s3_bucket.secure_data.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "secure_data" {
  bucket = aws_s3_bucket.secure_data.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.storage.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_logging" "secure_data" {
  bucket = aws_s3_bucket.secure_data.id

  target_bucket = aws_s3_bucket.access_logs.id
  target_prefix = "secure-data-access-logs/"
}

resource "aws_s3_bucket_lifecycle_configuration" "secure_data" {
  bucket = aws_s3_bucket.secure_data.id

  rule {
    id     = "cleanup-noncurrent-and-multipart"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = var.s3_noncurrent_expiration_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

data "aws_iam_policy_document" "secure_data_bucket_policy" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:*"]

    resources = [
      aws_s3_bucket.secure_data.arn,
      "${aws_s3_bucket.secure_data.arn}/*"
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid    = "DenyUnencryptedOrWrongKMSUploads"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.secure_data.arn}/*"]

    condition {
      test     = "StringNotEquals"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["aws:kms"]
    }
  }
}

resource "aws_s3_bucket_policy" "secure_data" {
  bucket = aws_s3_bucket.secure_data.id
  policy = data.aws_iam_policy_document.secure_data_bucket_policy.json
}

# =============================================================================
# 3. AWS Secrets Manager (HashiCorp Vault / GCP Secret Manager Equivalent)
#    Note: We create the secret shell here and populate a non-production
#    placeholder version ONLY when use_localstack = true. In real AWS prod,
#    inject secret values out-of-band (never hardcode real secrets in Git!).
# =============================================================================
resource "aws_secretsmanager_secret" "app_db_credentials" {
  name                    = "${local.name_prefix}/app/db-credentials"
  description             = "Database connection secret encrypted with dedicated Secrets CMK"
  kms_key_id              = aws_kms_key.secrets.arn
  recovery_window_in_days = var.secret_recovery_window_days

  tags = {
    Name = "${local.name_prefix}-app-db-credentials"
  }
}

resource "aws_secretsmanager_secret_version" "localstack_demo" {
  count     = var.use_localstack ? 1 : 0
  secret_id = aws_secretsmanager_secret.app_db_credentials.id

  # Demo value ONLY for LocalStack testing — never store real credentials in Terraform!
  secret_string = jsonencode({
    engine   = "postgres"
    host     = "db.internal.aws-lab.local"
    port     = 5432
    dbname   = "platform"
    username = "app_service"
  })
}

# =============================================================================
# 4. AWS SSM Parameter Store (Standard Tier = 100% FREE in Real AWS!)
#    Use SecureString with CMK for app config & non-rotating secrets.
# =============================================================================
resource "aws_ssm_parameter" "app_config_endpoint" {
  # Note: AWS SSM reserves any parameter path starting with /aws or /ssm,
  # so we always namespace under /platform/<prefix>/...
  name        = "/platform/${local.name_prefix}/app/api-endpoint"
  description = "KMS-encrypted internal API endpoint stored in SSM Parameter Store (Free Tier)"
  type        = "SecureString"
  key_id      = aws_kms_key.secrets.arn
  value       = "https://api.internal.aws-lab.local/v1"

  tags = {
    Name = "${local.name_prefix}-app-api-endpoint"
  }
}
