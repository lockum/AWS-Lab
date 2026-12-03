# =============================================================================
# Dedicated KMS CMK (Auto-Rotation) for Container Supply Chain & EKS Secrets
# Encrypts: Amazon ECR container layers, SSM config, and EKS etcd secrets
# =============================================================================
data "aws_iam_policy_document" "containers_cmk_policy" {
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
    sid    = "AllowECRAndSSMCryptoViaService"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.account_id}:root"]
    }

    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncryptFrom",
      "kms:ReEncryptTo",
      "kms:GenerateDataKey",
      "kms:DescribeKey",
      "kms:CreateGrant"
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values = [
        "ecr.${var.aws_region}.amazonaws.com",
        "ssm.${var.aws_region}.amazonaws.com"
      ]
    }

    condition {
      test     = "StringEquals"
      variable = "kms:CallerAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_kms_key" "containers" {
  description             = "Dedicated CMK for ${local.name_prefix} ECR container registry and EKS secrets"
  deletion_window_in_days = var.kms_deletion_window_days
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.containers_cmk_policy.json

  tags = {
    Name    = "${local.name_prefix}-containers-cmk"
    Purpose = "ecr-and-eks-encryption"
  }
}

resource "aws_kms_alias" "containers" {
  name          = "alias/${local.name_prefix}-containers"
  target_key_id = aws_kms_key.containers.key_id
}
