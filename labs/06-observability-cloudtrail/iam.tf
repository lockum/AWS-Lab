# =============================================================================
# Least-Privilege IAM Role for CloudTrail -> CloudWatch Logs Delivery
# Plus Read-Only Security Auditor Role (SOC Analyst / SIEM Reader)
# =============================================================================
data "aws_iam_policy_document" "cloudtrail_cw_assume" {
  statement {
    sid     = "AllowCloudTrailServiceAssume"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_iam_role" "cloudtrail_cw_delivery" {
  name               = "${local.name_prefix}-cloudtrail-cw-role"
  description        = "Role allowing CloudTrail to deliver audit events strictly to its CloudWatch Log Group"
  assume_role_policy = data.aws_iam_policy_document.cloudtrail_cw_assume.json
}

data "aws_iam_policy_document" "cloudtrail_cw_delivery" {
  statement {
    sid    = "WriteCloudTrailEventsToDedicatedLogGroup"
    effect = "Allow"

    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]

    resources = [
      "${aws_cloudwatch_log_group.audit_events.arn}:*"
    ]
  }
}

resource "aws_iam_role_policy" "cloudtrail_cw_delivery" {
  name   = "${local.name_prefix}-cloudtrail-cw-publish"
  role   = aws_iam_role.cloudtrail_cw_delivery.id
  policy = data.aws_iam_policy_document.cloudtrail_cw_delivery.json
}

# -----------------------------------------------------------------------------
# Keyless SOC Auditor Role (Read-Only Forensics Access — Cannot Delete Logs!)
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "soc_auditor_assume" {
  statement {
    sid     = "AllowSameAccountSOCAssume"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.account_id}:root"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_iam_role" "soc_auditor" {
  name                 = "${local.name_prefix}-soc-auditor-readonly"
  description          = "Keyless read-only role for SOC forensics investigation without log deletion rights"
  assume_role_policy   = data.aws_iam_policy_document.soc_auditor_assume.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "soc_auditor_policy" {
  statement {
    sid    = "ReadAuditLogsAndAlarmsOnly"
    effect = "Allow"

    actions = [
      "logs:FilterLogEvents",
      "logs:GetLogEvents",
      "logs:DescribeLogStreams",
      "cloudwatch:DescribeAlarms"
    ]

    resources = [
      aws_cloudwatch_log_group.audit_events.arn,
      "${aws_cloudwatch_log_group.audit_events.arn}:*",
      aws_cloudwatch_metric_alarm.root_account_usage.arn,
      aws_cloudwatch_metric_alarm.unauthorized_api_calls.arn
    ]
  }
}

resource "aws_iam_policy" "soc_auditor" {
  name        = "${local.name_prefix}-soc-auditor-policy"
  description = "Read-only permissions for SOC investigators to query audit logs and alarms"
  policy      = data.aws_iam_policy_document.soc_auditor_policy.json
}

resource "aws_iam_role_policy_attachment" "soc_auditor" {
  role       = aws_iam_role.soc_auditor.name
  policy_arn = aws_iam_policy.soc_auditor.arn
}
