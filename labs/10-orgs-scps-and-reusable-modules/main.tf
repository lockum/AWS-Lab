data "aws_caller_identity" "current" {}

locals {
  name_prefix = "${var.project_name}-${var.environment}"
  account_id  = var.use_localstack ? "000000000000" : data.aws_caller_identity.current.account_id
}

# =============================================================================
# 1. Shared Platform KMS CMK + Central Access Logs Bucket
# =============================================================================
data "aws_iam_policy_document" "platform_cmk_policy" {
  statement {
    sid    = "EnableAccountRootAdministration"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.account_id}:root"]
    }

    actions = [
      "kms:Create*",
      "kms:Describe*",
      "kms:Enable*",
      "kms:List*",
      "kms:Put*",
      "kms:Update*",
      "kms:Revoke*",
      "kms:Disable*",
      "kms:Get*",
      "kms:Delete*",
      "kms:TagResource",
      "kms:UntagResource",
      "kms:ScheduleKeyDeletion",
      "kms:CancelKeyDeletion"
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "kms:CallerAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_kms_key" "platform" {
  description             = "Platform CMK consumed by reusable hardened-s3 child module instances"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.platform_cmk_policy.json
}

resource "aws_s3_bucket" "central_access_logs" {
  bucket        = "${local.name_prefix}-golden-mod-logs-${local.account_id}"
  force_destroy = var.environment == "sandbox"
}

resource "aws_s3_bucket_public_access_block" "central_access_logs" {
  bucket = aws_s3_bucket.central_access_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "central_access_logs" {
  bucket = aws_s3_bucket.central_access_logs.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "central_access_logs" {
  bucket = aws_s3_bucket.central_access_logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.platform.arn
    }
    bucket_key_enabled = true
  }
}

# =============================================================================
# 2. DRY Platform Engineering: Consuming `modules/hardened-s3` Twice!
#    Notice how 7 lines of code automatically enforce all 5 CIS S3 guardrails!
# =============================================================================
module "release_artifacts_bucket" {
  source = "../../modules/hardened-s3"

  bucket_name          = "${local.name_prefix}-release-artifacts-${local.account_id}"
  kms_key_arn          = aws_kms_key.platform.arn
  access_log_bucket_id = aws_s3_bucket.central_access_logs.id
  force_destroy        = var.environment == "sandbox"
}

module "dr_backups_bucket" {
  source = "../../modules/hardened-s3"

  bucket_name               = "${local.name_prefix}-dr-backups-${local.account_id}"
  kms_key_arn               = aws_kms_key.platform.arn
  access_log_bucket_id      = aws_s3_bucket.central_access_logs.id
  force_destroy             = var.environment == "sandbox"
  noncurrent_retention_days = 180
}
