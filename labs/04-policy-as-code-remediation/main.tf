data "aws_caller_identity" "current" {}

locals {
  name_prefix   = "${var.project_name}-${var.environment}"
  account_id    = var.use_localstack ? "000000000000" : data.aws_caller_identity.current.account_id
  function_name = "${local.name_prefix}-s3-public-remediator"
}

# =============================================================================
# 1. Monitored S3 Bucket + Hardened Access Logs Bucket
#    Starts compliant; any attempt to disable PublicAccessBlock triggers
#    EventBridge -> Lambda auto-remediation (Kyverno Mutate equivalent).
# =============================================================================
resource "aws_s3_bucket" "monitored_logs" {
  bucket        = "${local.name_prefix}-monitored-logs-${local.account_id}"
  force_destroy = var.environment == "sandbox"

  tags = {
    Name = "${local.name_prefix}-monitored-logs"
  }
}

resource "aws_s3_bucket_public_access_block" "monitored_logs" {
  bucket = aws_s3_bucket.monitored_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "monitored_logs" {
  bucket = aws_s3_bucket.monitored_logs.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "monitored_logs" {
  bucket = aws_s3_bucket.monitored_logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.remediation.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket" "monitored_assets" {
  bucket        = "${local.name_prefix}-monitored-assets-${local.account_id}"
  force_destroy = var.environment == "sandbox"

  tags = {
    Name      = "${local.name_prefix}-monitored-assets"
    Protected = "auto-remediated"
  }
}

resource "aws_s3_bucket_public_access_block" "monitored_assets" {
  bucket = aws_s3_bucket.monitored_assets.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "monitored_assets" {
  bucket = aws_s3_bucket.monitored_assets.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "monitored_assets" {
  bucket = aws_s3_bucket.monitored_assets.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.remediation.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_logging" "monitored_assets" {
  bucket = aws_s3_bucket.monitored_assets.id

  target_bucket = aws_s3_bucket.monitored_logs.id
  target_prefix = "monitored-assets-logs/"
}

# =============================================================================
# 2. KMS-Encrypted SNS Security Alert Topic + SQS Dead-Letter Queue (HA Resilience)
# =============================================================================
resource "aws_sns_topic" "security_alerts" {
  name              = "${local.name_prefix}-security-remediation-alerts"
  kms_master_key_id = aws_kms_key.remediation.arn

  tags = {
    Name = "${local.name_prefix}-security-remediation-alerts"
  }
}

resource "aws_sqs_queue" "remediation_dlq" {
  name                      = "${local.name_prefix}-remediation-dlq"
  kms_master_key_id         = aws_kms_key.remediation.arn
  message_retention_seconds = 1209600 # 14 days (production standard for DLQ forensics)

  tags = {
    Name = "${local.name_prefix}-remediation-dlq"
  }
}

# =============================================================================
# 3. Auto-Remediation Lambda Function (Python 3.12, X-Ray Active Tracing, DLQ)
# =============================================================================
resource "aws_cloudwatch_log_group" "remediator" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.remediation.arn

  tags = {
    Name = "${local.function_name}-logs"
  }
}

data "archive_file" "remediator_zip" {
  type        = "zip"
  source_file = "${path.module}/lambda/remediate_s3.py"
  output_path = "${path.module}/.terraform/remediate_s3.zip"
}

resource "aws_lambda_function" "s3_public_remediator" {
  function_name    = local.function_name
  description      = "Auto-remediates S3 PublicAccessBlock drift and alerts via SNS"
  role             = aws_iam_role.remediator_exec.arn
  handler          = "remediate_s3.handler"
  runtime          = "python3.12"
  filename         = data.archive_file.remediator_zip.output_path
  source_code_hash = data.archive_file.remediator_zip.output_base64sha256
  timeout          = 30
  memory_size      = 128
  kms_key_arn      = aws_kms_key.remediation.arn

  dead_letter_config {
    target_arn = aws_sqs_queue.remediation_dlq.arn
  }

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      SNS_ALERT_TOPIC_ARN   = aws_sns_topic.security_alerts.arn
      ALLOWED_BUCKET_PREFIX = "${local.name_prefix}-"
    }
  }

  depends_on = [aws_cloudwatch_log_group.remediator]
}

# =============================================================================
# 4. Amazon EventBridge Rule — Real-Time Drift Detection
#    Matches S3 CloudTrail API calls that delete or modify PublicAccessBlock
#    (or custom simulation events on our lab event pattern).
# =============================================================================
resource "aws_cloudwatch_event_rule" "s3_public_drift" {
  name        = "${local.name_prefix}-s3-public-drift-rule"
  description = "Detects S3 PublicAccessBlock tampering and triggers Lambda auto-remediation"

  event_pattern = jsonencode({
    source      = ["aws.s3", "custom.aws-lab.security"]
    detail-type = ["AWS API Call via CloudTrail", "S3 Drift Simulation"]
    detail = {
      eventName = [
        "DeleteBucketPublicAccessBlock",
        "PutBucketPublicAccessBlock",
        "PutBucketAcl"
      ]
    }
  })
}

resource "aws_cloudwatch_event_target" "trigger_remediator" {
  rule      = aws_cloudwatch_event_rule.s3_public_drift.name
  target_id = "S3PublicAutoRemediator"
  arn       = aws_lambda_function.s3_public_remediator.arn
}

resource "aws_lambda_permission" "allow_eventbridge" {
  statement_id  = "AllowExecutionFromEventBridgeDriftRule"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.s3_public_remediator.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.s3_public_drift.arn
}
