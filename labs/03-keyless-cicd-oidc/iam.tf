# =============================================================================
# 1. CI/CD IAM Permission Boundary (Hard Guardrail Ceiling for GitHub Actions)
#    Even if someone misconfigures the Apply role policy, it can NEVER:
#      - Deploy outside the approved AWS region
#      - Create static IAM access keys or delete its own Permission Boundary
#      - Touch AWS Organizations / Billing / Root account settings
# =============================================================================
data "aws_iam_policy_document" "cicd_permission_boundary" {
  statement {
    sid    = "AllowScopedInfrastructureInApprovedRegion"
    effect = "Allow"

    actions = [
      "ec2:Describe*",
      "ec2:CreateVpc",
      "ec2:DeleteVpc",
      "ec2:CreateSubnet",
      "ec2:DeleteSubnet",
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket",
      "kms:Decrypt",
      "kms:Encrypt",
      "kms:GenerateDataKey",
      "kms:DescribeKey",
      "iam:GetRole",
      "iam:GetPolicy",
      "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies"
    ]

    resources = [
      aws_s3_bucket.tf_state.arn,
      "${aws_s3_bucket.tf_state.arn}/*",
      aws_kms_key.tf_state.arn,
      "arn:aws:iam::${local.account_id}:role/${local.name_prefix}-*",
      "arn:aws:iam::${local.account_id}:policy/${local.name_prefix}-*",
      "arn:aws:ec2:${var.aws_region}:${local.account_id}:*"
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  statement {
    sid    = "DenyPrivilegeEscalationAndStaticKeys"
    effect = "Deny"

    actions = [
      "iam:CreateAccessKey",
      "iam:CreateLoginProfile",
      "iam:DeleteRolePermissionsBoundary",
      "iam:PutRolePermissionsBoundary",
      "organizations:*"
    ]

    resources = [
      "arn:aws:iam::${local.account_id}:role/${local.name_prefix}-*",
      "arn:aws:iam::${local.account_id}:user/*"
    ]
  }
}

resource "aws_iam_policy" "cicd_permission_boundary" {
  name        = "${local.name_prefix}-cicd-oidc-boundary"
  description = "Permission boundary capping region and blocking privilege escalation for CI/CD OIDC roles"
  policy      = data.aws_iam_policy_document.cicd_permission_boundary.json
}

# =============================================================================
# 2. Role A: GitHub Actions Read-Only PLAN Role (Safe for Pull Requests)
#    Trust Policy: Strictly pinned to exact org/repo (PRs + protected branch).
# =============================================================================
data "aws_iam_policy_document" "github_oidc_plan_trust" {
  statement {
    sid     = "AllowGitHubOIDCPlanForExactRepo"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github_actions.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:${var.github_org}/${var.github_repo}:pull_request",
        "repo:${var.github_org}/${var.github_repo}:ref:refs/heads/${var.protected_branch}"
      ]
    }
  }
}

resource "aws_iam_role" "github_oidc_plan" {
  name                 = "${local.name_prefix}-github-oidc-plan"
  description          = "Keyless read-only GitHub Actions OIDC role for PR terraform plan"
  assume_role_policy   = data.aws_iam_policy_document.github_oidc_plan_trust.json
  permissions_boundary = aws_iam_policy.cicd_permission_boundary.arn
  max_session_duration = 3600
}

data "aws_iam_policy_document" "github_oidc_plan_policy" {
  statement {
    sid    = "ReadTerraformStateOverTLS"
    effect = "Allow"

    actions = [
      "s3:GetObject",
      "s3:ListBucket"
    ]

    resources = [
      aws_s3_bucket.tf_state.arn,
      "${aws_s3_bucket.tf_state.arn}/*"
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["true"]
    }
  }

  statement {
    sid    = "DecryptTerraformStateViaS3Only"
    effect = "Allow"

    actions = [
      "kms:Decrypt",
      "kms:DescribeKey"
    ]

    resources = [aws_kms_key.tf_state.arn]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["s3.${var.aws_region}.amazonaws.com"]
    }
  }

  statement {
    sid    = "ReadOnlyInspectForTerraformPlan"
    effect = "Allow"

    actions = [
      "iam:GetRole",
      "iam:GetPolicy",
      "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies"
    ]

    resources = [
      "arn:aws:iam::${local.account_id}:role/${local.name_prefix}-*",
      "arn:aws:iam::${local.account_id}:policy/${local.name_prefix}-*"
    ]
  }
}

resource "aws_iam_policy" "github_oidc_plan" {
  name        = "${local.name_prefix}-github-oidc-plan-policy"
  description = "Least-privilege read-only policy for GitHub Actions PR terraform plan"
  policy      = data.aws_iam_policy_document.github_oidc_plan_policy.json
}

resource "aws_iam_role_policy_attachment" "github_oidc_plan" {
  role       = aws_iam_role.github_oidc_plan.name
  policy_arn = aws_iam_policy.github_oidc_plan.arn
}

# =============================================================================
# 3. Role B: GitHub Actions APPLY Role (Protected Branch & Environment ONLY)
#    Pull Requests can NEVER assume this role — blocks untrusted PR takeover!
# =============================================================================
data "aws_iam_policy_document" "github_oidc_apply_trust" {
  statement {
    sid     = "AllowGitHubOIDCApplyOnlyFromProtectedBranchOrEnv"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github_actions.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:${var.github_org}/${var.github_repo}:ref:refs/heads/${var.protected_branch}",
        "repo:${var.github_org}/${var.github_repo}:environment:${var.github_environment_name}"
      ]
    }
  }
}

resource "aws_iam_role" "github_oidc_apply" {
  name                 = "${local.name_prefix}-github-oidc-apply"
  description          = "Keyless GitHub Actions OIDC deploy role restricted to protected branch/environment"
  assume_role_policy   = data.aws_iam_policy_document.github_oidc_apply_trust.json
  permissions_boundary = aws_iam_policy.cicd_permission_boundary.arn
  max_session_duration = 3600
}

data "aws_iam_policy_document" "github_oidc_apply_policy" {
  statement {
    sid    = "ManageTerraformStateAndNativeLockfileOverTLS"
    effect = "Allow"

    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket"
    ]

    resources = [
      aws_s3_bucket.tf_state.arn,
      "${aws_s3_bucket.tf_state.arn}/*"
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["true"]
    }
  }

  statement {
    sid    = "EncryptDecryptTerraformStateViaS3Only"
    effect = "Allow"

    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:GenerateDataKey",
      "kms:DescribeKey"
    ]

    resources = [aws_kms_key.tf_state.arn]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["s3.${var.aws_region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_policy" "github_oidc_apply" {
  name        = "${local.name_prefix}-github-oidc-apply-policy"
  description = "Least-privilege state and deploy policy for protected GitHub Actions Apply role"
  policy      = data.aws_iam_policy_document.github_oidc_apply_policy.json
}

resource "aws_iam_role_policy_attachment" "github_oidc_apply" {
  role       = aws_iam_role.github_oidc_apply.name
  policy_arn = aws_iam_policy.github_oidc_apply.arn
}
