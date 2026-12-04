data "aws_caller_identity" "current" {}

locals {
  name_prefix = "${var.project_name}-${var.environment}"
  account_id  = var.use_localstack ? "000000000000" : data.aws_caller_identity.current.account_id
}

# =============================================================================
# 1. Dedicated KMS CMK Encrypting GitOps Secrets in AWS Secrets Manager
# =============================================================================
data "aws_iam_policy_document" "gitops_cmk_policy" {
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

  statement {
    sid    = "AllowSecretsManagerViaService"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.account_id}:root"]
    }

    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:GenerateDataKey",
      "kms:DescribeKey"
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.aws_region}.amazonaws.com"]
    }
  }
}

resource "aws_kms_key" "gitops" {
  description             = "Dedicated CMK for ${local.name_prefix} GitOps External Secrets Operator"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.gitops_cmk_policy.json
}

resource "aws_kms_alias" "gitops" {
  name          = "alias/${local.name_prefix}-gitops"
  target_key_id = aws_kms_key.gitops.key_id
}

# =============================================================================
# 2. AWS Secrets Manager Secret (Pulled into Kubernetes by ESO + Displayed in UI!)
# =============================================================================
resource "aws_secretsmanager_secret" "gitops_app" {
  name                    = "${local.name_prefix}/gitops/app-runtime"
  description             = "Runtime cloud metadata pulled into Kubernetes by External Secrets Operator"
  kms_key_id              = aws_kms_key.gitops.arn
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "localstack_demo" {
  count     = var.use_localstack ? 1 : 0
  secret_id = aws_secretsmanager_secret.gitops_app.id

  secret_string = jsonencode({
    db_engine     = "aurora-postgresql-16"
    db_endpoint   = "db.internal.aws-lab.local:5432"
    kms_key_alias = aws_kms_alias.gitops.name
    secret_origin = "LocalStack AWS Secrets Manager -> External Secrets Operator -> K8s Pod"
  })
}
