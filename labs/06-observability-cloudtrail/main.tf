data "aws_caller_identity" "current" {}

locals {
  name_prefix    = "${var.project_name}-${var.environment}"
  account_id     = var.use_localstack ? "000000000000" : data.aws_caller_identity.current.account_id
  audit_log_name = "/aws/security/${local.name_prefix}-cloudtrail-events"
  metric_ns      = "${var.project_name}/CISSecurityBenchmark"
}

# =============================================================================
# 1. Immutable Audit Archive S3 Bucket + Access Logs Bucket (5-Point Hardened)
# =============================================================================
resource "aws_s3_bucket" "audit_access_logs" {
  bucket        = "${local.name_prefix}-audit-s3-logs-${local.account_id}"
  force_destroy = var.environment == "sandbox"

  tags = {
    Name = "${local.name_prefix}-audit-s3-logs"
  }
}

resource "aws_s3_bucket_public_access_block" "audit_access_logs" {
  bucket = aws_s3_bucket.audit_access_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "audit_access_logs" {
  bucket = aws_s3_bucket.audit_access_logs.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "audit_access_logs" {
  bucket = aws_s3_bucket.audit_access_logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.audit.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket" "audit_archive" {
  bucket        = "${local.name_prefix}-cloudtrail-archive-${local.account_id}"
  force_destroy = var.environment == "sandbox"

  tags = {
    Name = "${local.name_prefix}-cloudtrail-archive"
    Role = "immutable-audit-trail"
  }
}

resource "aws_s3_bucket_public_access_block" "audit_archive" {
  bucket = aws_s3_bucket.audit_archive.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "audit_archive" {
  bucket = aws_s3_bucket.audit_archive.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "audit_archive" {
  bucket = aws_s3_bucket.audit_archive.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.audit.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_logging" "audit_archive" {
  bucket = aws_s3_bucket.audit_archive.id

  target_bucket = aws_s3_bucket.audit_access_logs.id
  target_prefix = "cloudtrail-bucket-access/"
}

data "aws_iam_policy_document" "audit_archive_policy" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:*"]

    resources = [
      aws_s3_bucket.audit_archive.arn,
      "${aws_s3_bucket.audit_archive.arn}/*"
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid    = "AllowCloudTrailAclCheck"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.audit_archive.arn]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }

  statement {
    sid    = "AllowCloudTrailWriteStrictlyForAccount"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.audit_archive.arn}/AWSLogs/${local.account_id}/*"]

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_s3_bucket_policy" "audit_archive" {
  bucket = aws_s3_bucket.audit_archive.id
  policy = data.aws_iam_policy_document.audit_archive_policy.json
}

# =============================================================================
# 2. KMS-Encrypted CloudWatch Audit Log Group + SOC Incident SNS Topic
# =============================================================================
resource "aws_cloudwatch_log_group" "audit_events" {
  name              = local.audit_log_name
  retention_in_days = var.audit_log_retention_days
  kms_key_id        = aws_kms_key.audit.arn

  tags = {
    Name = "${local.name_prefix}-audit-events"
  }
}

resource "aws_sns_topic" "soc_critical_alerts" {
  name              = "${local.name_prefix}-soc-critical-alerts"
  kms_master_key_id = aws_kms_key.audit.arn

  tags = {
    Name = "${local.name_prefix}-soc-critical-alerts"
  }
}

# =============================================================================
# 3. CIS AWS Foundations Benchmark Metric Filters & Real-Time Alarms
#    - CIS 4.3: Root Account Usage Detection (Threshold >= 1 -> Immediate Alert!)
#    - CIS 4.1: Unauthorized API Calls Spike Detection (AccessDenied / Brute Force)
# =============================================================================
resource "aws_cloudwatch_log_metric_filter" "root_account_usage" {
  name           = "${local.name_prefix}-cis-4-3-root-usage"
  pattern        = "{ $.userIdentity.type = \"Root\" && $.userIdentity.invokedBy NOT EXISTS && $.eventType != \"AwsServiceEvent\" }"
  log_group_name = aws_cloudwatch_log_group.audit_events.name

  metric_transformation {
    name          = "RootAccountUsageCount"
    namespace     = local.metric_ns
    value         = "1"
    default_value = "0"
  }
}

resource "aws_cloudwatch_metric_alarm" "root_account_usage" {
  alarm_name          = "${local.name_prefix}-cis-4-3-root-account-used"
  alarm_description   = "CRITICAL CIS 4.3: Root account activity detected in AWS account"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = aws_cloudwatch_log_metric_filter.root_account_usage.metric_transformation[0].name
  namespace           = local.metric_ns
  period              = 60
  statistic           = "Sum"
  threshold           = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.soc_critical_alerts.arn]
}

resource "aws_cloudwatch_log_metric_filter" "unauthorized_api_calls" {
  name           = "${local.name_prefix}-cis-4-1-unauthorized-calls"
  pattern        = "{ ($.errorCode = \"*UnauthorizedOperation\") || ($.errorCode = \"AccessDenied*\") }"
  log_group_name = aws_cloudwatch_log_group.audit_events.name

  metric_transformation {
    name          = "UnauthorizedAPICallCount"
    namespace     = local.metric_ns
    value         = "1"
    default_value = "0"
  }
}

resource "aws_cloudwatch_metric_alarm" "unauthorized_api_calls" {
  alarm_name          = "${local.name_prefix}-cis-4-1-unauthorized-api-spike"
  alarm_description   = "HIGH CIS 4.1: Spike in AccessDenied or UnauthorizedOperation API calls"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = aws_cloudwatch_log_metric_filter.unauthorized_api_calls.metric_transformation[0].name
  namespace           = local.metric_ns
  period              = 300
  statistic           = "Sum"
  threshold           = 5
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.soc_critical_alerts.arn]
}
