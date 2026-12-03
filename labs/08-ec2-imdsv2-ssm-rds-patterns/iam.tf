# =============================================================================
# EC2 Instance Profile: SSM Session Manager (Zero SSH) + Passwordless RDS Auth
# =============================================================================
data "aws_iam_policy_document" "ec2_assume" {
  statement {
    sid     = "AllowEC2ServiceAssume"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ec2_ssm_rds" {
  name               = "${local.name_prefix}-ec2-ssm-rds-role"
  description        = "Keyless EC2 role enabling SSM Session Manager shell and passwordless RDS IAM login"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

data "aws_iam_policy_document" "ec2_ssm_rds_policy" {
  statement {
    sid    = "AllowSSMSessionManagerControlChannel"
    effect = "Allow"

    actions = [
      "ssm:UpdateInstanceInformation",
      "ssmmessages:CreateControlChannel",
      "ssmmessages:CreateDataChannel",
      "ssmmessages:OpenControlChannel",
      "ssmmessages:OpenDataChannel"
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  statement {
    sid    = "AllowPasswordlessRDSIAMAuthentication"
    effect = "Allow"

    actions = ["rds-db:connect"]

    resources = [
      "arn:aws:rds-db:${var.aws_region}:${local.account_id}:dbuser:*/app_iam_user"
    ]
  }
}

resource "aws_iam_policy" "ec2_ssm_rds" {
  name        = "${local.name_prefix}-ec2-ssm-rds-policy"
  description = "Least-privilege SSM Session Manager and RDS IAM DB Auth policy"
  policy      = data.aws_iam_policy_document.ec2_ssm_rds_policy.json
}

resource "aws_iam_role_policy_attachment" "ec2_ssm_rds" {
  role       = aws_iam_role.ec2_ssm_rds.name
  policy_arn = aws_iam_policy.ec2_ssm_rds.arn
}

resource "aws_iam_instance_profile" "ec2_ssm_rds" {
  name = "${local.name_prefix}-ec2-ssm-rds-profile"
  role = aws_iam_role.ec2_ssm_rds.name
}
