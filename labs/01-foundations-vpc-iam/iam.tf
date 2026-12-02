# -----------------------------------------------------------------------------
# IAM Permission Boundary (Guardrail Ceiling — analogous to Kyverno/OPA Policy)
# Caps maximum permissions any platform workload role can ever exercise,
# even if someone attaches a broader policy later.
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "workload_permission_boundary" {
  statement {
    sid    = "AllowScopedWorkloadServicesInApprovedRegion"
    effect = "Allow"

    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:ListBucket",
      "kms:Decrypt",
      "kms:GenerateDataKey",
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]

    resources = [
      "arn:aws:s3:::${local.name_prefix}-*",
      "arn:aws:s3:::${local.name_prefix}-*/*",
      aws_kms_key.foundations.arn,
      "arn:aws:logs:${var.aws_region}:${local.account_id}:log-group:/aws/${local.name_prefix}/*"
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  statement {
    sid    = "DenyPrivilegeEscalationAndBoundaryTampering"
    effect = "Deny"

    actions = [
      "iam:DeleteRolePermissionsBoundary",
      "iam:PutRolePermissionsBoundary",
      "iam:CreateAccessKey",
      "iam:AttachRolePolicy",
      "iam:PutRolePolicy"
    ]

    resources = [
      "arn:aws:iam::${local.account_id}:role/${local.name_prefix}-*"
    ]
  }
}

resource "aws_iam_policy" "workload_permission_boundary" {
  name        = "${local.name_prefix}-workload-boundary"
  description = "Permission boundary capping region and blocking privilege escalation"
  policy      = data.aws_iam_policy_document.workload_permission_boundary.json
}

# -----------------------------------------------------------------------------
# Keyless Workload IAM Role (Assumed via STS AssumeRole — Zero Static Keys)
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "workload_assume_role" {
  statement {
    sid     = "AllowSameAccountSTSAssumeRole"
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

resource "aws_iam_role" "private_workload" {
  name                 = "${local.name_prefix}-private-workload-role"
  description          = "Keyless workload role protected by an IAM Permission Boundary"
  assume_role_policy   = data.aws_iam_policy_document.workload_assume_role.json
  permissions_boundary = aws_iam_policy.workload_permission_boundary.arn
  max_session_duration = 3600
}

data "aws_iam_policy_document" "workload_least_privilege" {
  statement {
    sid    = "AllowScopedS3ReadOnly"
    effect = "Allow"

    actions = [
      "s3:GetObject",
      "s3:ListBucket"
    ]

    resources = [
      "arn:aws:s3:::${local.name_prefix}-*",
      "arn:aws:s3:::${local.name_prefix}-*/*"
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["true"]
    }
  }
}

resource "aws_iam_policy" "workload_least_privilege" {
  name        = "${local.name_prefix}-workload-s3-readonly"
  description = "Least-privilege S3 read-only policy enforced over TLS"
  policy      = data.aws_iam_policy_document.workload_least_privilege.json
}

resource "aws_iam_role_policy_attachment" "workload_least_privilege" {
  role       = aws_iam_role.private_workload.name
  policy_arn = aws_iam_policy.workload_least_privilege.arn
}

# -----------------------------------------------------------------------------
# VPC Flow Logs IAM Role (Strictly Scoped to the VPC Flow Logs Log Group)
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "vpc_flow_logs_assume" {
  statement {
    sid     = "AllowVPCFlowLogsService"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_iam_role" "vpc_flow_logs" {
  name               = "${local.name_prefix}-vpc-flow-logs-role"
  description        = "Role allowing VPC Flow Logs to publish strictly to its CloudWatch Log Group"
  assume_role_policy = data.aws_iam_policy_document.vpc_flow_logs_assume.json
}

data "aws_iam_policy_document" "vpc_flow_logs_publish" {
  statement {
    sid    = "AllowWriteOnlyToFlowLogGroup"
    effect = "Allow"

    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogStreams"
    ]

    resources = [
      aws_cloudwatch_log_group.vpc_flow_logs.arn,
      "${aws_cloudwatch_log_group.vpc_flow_logs.arn}:*"
    ]
  }
}

resource "aws_iam_role_policy" "vpc_flow_logs_publish" {
  name   = "${local.name_prefix}-vpc-flow-logs-publish"
  role   = aws_iam_role.vpc_flow_logs.id
  policy = data.aws_iam_policy_document.vpc_flow_logs_publish.json
}
