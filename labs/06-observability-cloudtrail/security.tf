# =============================================================================
# Dedicated Audit & SIEM KMS CMK (Auto-Rotation Enabled)
# Encrypts: Audit S3 Archive, CloudTrail Logs, CloudWatch Logs, and SOC SNS Topic
# =============================================================================
data "aws_iam_policy_document" "audit_cmk_policy" {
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
    sid    = "AllowCloudTrailAndCloudWatchAndSNS"
    effect = "Allow"

    principals {
      type = "Service"
      identifiers = [
        "cloudtrail.amazonaws.com",
        "logs.${var.aws_region}.amazonaws.com",
        "cloudwatch.amazonaws.com",
        "sns.amazonaws.com"
      ]
    }

    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncryptFrom",
      "kms:ReEncryptTo",
      "kms:GenerateDataKey",
      "kms:GenerateDataKeyWithoutPlaintext",
      "kms:DescribeKey"
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_kms_key" "audit" {
  description             = "Dedicated CMK for ${local.name_prefix} CloudTrail audit archive and SOC alerts"
  deletion_window_in_days = var.kms_deletion_window_days
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.audit_cmk_policy.json

  tags = {
    Name    = "${local.name_prefix}-audit-siem-cmk"
    Purpose = "audit-and-siem"
  }
}

resource "aws_kms_alias" "audit" {
  name          = "alias/${local.name_prefix}-audit-siem"
  target_key_id = aws_kms_key.audit.key_id
}
