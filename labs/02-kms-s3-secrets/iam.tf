# =============================================================================
# Least-Privilege App Reader Role (Keyless STS AssumeRole)
# Grants read-only access ONLY to:
#   - This lab's S3 bucket (over TLS)
#   - This lab's Secrets Manager secret
#   - This lab's SSM parameter prefix
#   - KMS Decrypt strictly via S3, Secrets Manager, and SSM services
# =============================================================================
data "aws_iam_policy_document" "app_reader_assume" {
  statement {
    sid     = "AllowSameAccountSTSAssume"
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

resource "aws_iam_role" "app_reader" {
  name                 = "${local.name_prefix}-app-secrets-reader"
  description          = "Keyless least-privilege role for reading encrypted S3 data and secrets"
  assume_role_policy   = data.aws_iam_policy_document.app_reader_assume.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "app_reader_permissions" {
  statement {
    sid    = "ReadSecureDataBucketOverTLS"
    effect = "Allow"

    actions = [
      "s3:GetObject",
      "s3:ListBucket"
    ]

    resources = [
      aws_s3_bucket.secure_data.arn,
      "${aws_s3_bucket.secure_data.arn}/*"
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["true"]
    }
  }

  statement {
    sid    = "ReadSpecificSecret"
    effect = "Allow"

    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret"
    ]

    resources = [aws_secretsmanager_secret.app_db_credentials.arn]
  }

  statement {
    sid    = "ReadSpecificSSMParameters"
    effect = "Allow"

    actions = [
      "ssm:GetParameter",
      "ssm:GetParametersByPath"
    ]

    resources = [
      "arn:aws:ssm:${var.aws_region}:${local.account_id}:parameter/platform/${local.name_prefix}/app/*"
    ]
  }

  statement {
    sid    = "DecryptWithLabCMKsOnlyViaApprovedServices"
    effect = "Allow"

    actions = [
      "kms:Decrypt",
      "kms:DescribeKey"
    ]

    resources = [
      aws_kms_key.storage.arn,
      aws_kms_key.secrets.arn
    ]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values = [
        "s3.${var.aws_region}.amazonaws.com",
        "secretsmanager.${var.aws_region}.amazonaws.com",
        "ssm.${var.aws_region}.amazonaws.com"
      ]
    }
  }
}

resource "aws_iam_policy" "app_reader_permissions" {
  name        = "${local.name_prefix}-app-secrets-reader-policy"
  description = "Least-privilege read policy for S3, Secrets Manager, SSM, and KMS Decrypt"
  policy      = data.aws_iam_policy_document.app_reader_permissions.json
}

resource "aws_iam_role_policy_attachment" "app_reader_permissions" {
  role       = aws_iam_role.app_reader.name
  policy_arn = aws_iam_policy.app_reader_permissions.arn
}
