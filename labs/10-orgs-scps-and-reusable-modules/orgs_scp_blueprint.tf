# =============================================================================
# Multi-Account AWS Organizations & Service Control Policies (SCPs)
# Note: Policy JSON documents (`data.aws_iam_policy_document`) render and output
# locally in LocalStack so you can inspect the exact compiled SCP JSON, while the
# Organization attachment resources execute when `use_localstack = false`.
# =============================================================================

# SCP #1: Region Lock (Blocks workloads outside eu-central-1 while exempting Global Services!)
data "aws_iam_policy_document" "scp_region_lock" {
  statement {
    sid    = "DenyAllOutsideApprovedRegionsExceptGlobalServices"
    effect = "Deny"

    not_actions = [
      "iam:*",
      "organizations:*",
      "sts:*",
      "route53:*",
      "cloudfront:*",
      "budgets:*",
      "support:*"
    ]

    resources = ["*"]

    condition {
      test     = "StringNotEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }
}

# SCP #2: Block Member Account Root User & Guardrail Tampering
data "aws_iam_policy_document" "scp_baseline_guardrails" {
  statement {
    sid       = "DenyMemberAccountRootUserActivity"
    effect    = "Deny"
    actions   = ["*"]
    resources = ["*"]

    condition {
      test     = "StringLike"
      variable = "aws:PrincipalArn"
      values   = ["arn:aws:iam::*:root"]
    }
  }

  statement {
    sid    = "DenyDisablingAuditAndS3PublicAccessGuardrails"
    effect = "Deny"

    actions = [
      "cloudtrail:StopLogging",
      "cloudtrail:DeleteTrail",
      "s3:PutAccountPublicAccessBlock",
      "guardduty:DeleteDetector",
      "ec2:DisableEbsEncryptionByDefault"
    ]

    resources = ["*"]
  }
}

resource "aws_organizations_organization" "enterprise" {
  count = var.use_localstack ? 0 : 1

  feature_set = "ALL"
  enabled_policy_types = [
    "SERVICE_CONTROL_POLICY",
    "TAG_POLICY"
  ]
}

resource "aws_organizations_organizational_unit" "security" {
  count     = var.use_localstack ? 0 : 1
  name      = "Security"
  parent_id = aws_organizations_organization.enterprise[0].roots[0].id
}

resource "aws_organizations_organizational_unit" "workloads_prod" {
  count     = var.use_localstack ? 0 : 1
  name      = "WorkloadsProd"
  parent_id = aws_organizations_organization.enterprise[0].roots[0].id
}

resource "aws_organizations_policy" "region_lock" {
  count       = var.use_localstack ? 0 : 1
  name        = "${local.name_prefix}-scp-region-lock"
  description = "Restricts regional AWS services strictly to approved EU region"
  type        = "SERVICE_CONTROL_POLICY"
  content     = data.aws_iam_policy_document.scp_region_lock.json
}

resource "aws_organizations_policy" "baseline_guardrails" {
  count       = var.use_localstack ? 0 : 1
  name        = "${local.name_prefix}-scp-baseline-guardrails"
  description = "Blocks Root user actions and protects CloudTrail and S3 account guardrails"
  type        = "SERVICE_CONTROL_POLICY"
  content     = data.aws_iam_policy_document.scp_baseline_guardrails.json
}

resource "aws_organizations_policy_attachment" "prod_region_lock" {
  count     = var.use_localstack ? 0 : 1
  policy_id = aws_organizations_policy.region_lock[0].id
  target_id = aws_organizations_organizational_unit.workloads_prod[0].id
}

resource "aws_organizations_policy_attachment" "prod_baseline" {
  count     = var.use_localstack ? 0 : 1
  policy_id = aws_organizations_policy.baseline_guardrails[0].id
  target_id = aws_organizations_organizational_unit.workloads_prod[0].id
}
