# =============================================================================
# Least-Privilege IAM Execution Role and Permission Boundary for Remediator Lambda
# Note: Zero wildcards on S3 data actions — Lambda CANNOT read or delete S3 objects!
# It can ONLY restore PublicAccessBlock on buckets prefixed with our project name.
# =============================================================================
data "aws_iam_policy_document" "remediator_boundary" {
  statement {
    sid    = "AllowOnlyRemediationControlPlaneActions"
    effect = "Allow"

    actions = [
      "s3:GetBucketPublicAccessBlock",
      "s3:PutBucketPublicAccessBlock",
      "sns:Publish",
      "sqs:SendMessage",
      "kms:Decrypt",
      "kms:GenerateDataKey",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "xray:PutTraceSegments",
      "xray:PutTelemetryRecords"
    ]

    resources = [
      "arn:aws:s3:::${local.name_prefix}-*",
      aws_sns_topic.security_alerts.arn,
      aws_sqs_queue.remediation_dlq.arn,
      aws_kms_key.remediation.arn,
      "${aws_cloudwatch_log_group.remediator.arn}:*",
      "arn:aws:xray:${var.aws_region}:${local.account_id}:*"
    ]
  }

  statement {
    sid    = "ExplicitlyDenyDataPlaneAndPrivilegeEscalation"
    effect = "Deny"

    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:DeleteBucket",
      "iam:*"
    ]

    resources = ["*"]
  }
}

resource "aws_iam_policy" "remediator_boundary" {
  name        = "${local.name_prefix}-remediator-boundary"
  description = "Permission boundary ensuring remediation Lambda cannot read S3 objects or escalate IAM"
  policy      = data.aws_iam_policy_document.remediator_boundary.json
}

data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    sid     = "AllowLambdaServiceAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_iam_role" "remediator_exec" {
  name                 = "${local.name_prefix}-s3-remediator-role"
  description          = "Least-privilege execution role for S3 PublicAccessBlock auto-remediation Lambda"
  assume_role_policy   = data.aws_iam_policy_document.lambda_assume_role.json
  permissions_boundary = aws_iam_policy.remediator_boundary.arn
  max_session_duration = 3600
}

data "aws_iam_policy_document" "remediator_permissions" {
  statement {
    sid    = "EnforceS3PublicAccessBlockOnly"
    effect = "Allow"

    actions = [
      "s3:GetBucketPublicAccessBlock",
      "s3:PutBucketPublicAccessBlock"
    ]

    resources = [
      "arn:aws:s3:::${local.name_prefix}-*"
    ]
  }

  statement {
    sid       = "PublishSecurityIncidentAlerts"
    effect    = "Allow"
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.security_alerts.arn]
  }

  statement {
    sid       = "SendFailedEventsToDLQ"
    effect    = "Allow"
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.remediation_dlq.arn]
  }

  statement {
    sid    = "UseRemediationKMSKeyForSNSAndDLQ"
    effect = "Allow"

    actions = [
      "kms:Decrypt",
      "kms:GenerateDataKey"
    ]

    resources = [aws_kms_key.remediation.arn]
  }

  statement {
    sid    = "WriteAuditLogsToDedicatedLogGroup"
    effect = "Allow"

    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]

    resources = [
      "${aws_cloudwatch_log_group.remediator.arn}:*"
    ]
  }

  statement {
    sid    = "PublishXRayTraces"
    effect = "Allow"

    actions = [
      "xray:PutTraceSegments",
      "xray:PutTelemetryRecords"
    ]

    resources = [
      "arn:aws:xray:${var.aws_region}:${local.account_id}:*"
    ]
  }
}

resource "aws_iam_policy" "remediator_permissions" {
  name        = "${local.name_prefix}-s3-remediator-policy"
  description = "Least-privilege policy allowing Lambda to restore S3 PublicAccessBlock and publish SNS alerts"
  policy      = data.aws_iam_policy_document.remediator_permissions.json
}

resource "aws_iam_role_policy_attachment" "remediator_permissions" {
  role       = aws_iam_role.remediator_exec.name
  policy_arn = aws_iam_policy.remediator_permissions.arn
}
