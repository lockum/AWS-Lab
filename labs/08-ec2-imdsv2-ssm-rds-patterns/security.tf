# =============================================================================
# KMS CMK, CIS Default SG Lockdown, Zero-Inbound EC2 SG & SG-Chained RDS SG
# =============================================================================
data "aws_iam_policy_document" "compute_db_cmk_policy" {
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
    sid    = "AllowEBSRDSAndCloudWatchLogsCrypto"
    effect = "Allow"

    principals {
      type = "Service"
      identifiers = [
        "logs.${var.aws_region}.amazonaws.com",
        "rds.amazonaws.com"
      ]
    }

    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncryptFrom",
      "kms:ReEncryptTo",
      "kms:GenerateDataKey",
      "kms:GenerateDataKeyWithoutPlaintext",
      "kms:CreateGrant",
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

resource "aws_kms_key" "compute_db" {
  description             = "Dedicated CMK for ${local.name_prefix} EBS volumes, RDS storage, and Flow Logs"
  deletion_window_in_days = var.kms_deletion_window_days
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.compute_db_cmk_policy.json
}

resource "aws_cloudwatch_log_group" "flow_logs" {
  name              = "/aws/vpc/${local.name_prefix}-compute-db-flow-logs"
  retention_in_days = 30
  kms_key_id        = aws_kms_key.compute_db.arn
}

data "aws_iam_policy_document" "flow_logs_assume" {
  statement {
    sid     = "AllowFlowLogsAssume"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "flow_logs" {
  name               = "${local.name_prefix}-compute-db-flow-logs-role"
  description        = "Role allowing VPC Flow Logs to publish to CloudWatch"
  assume_role_policy = data.aws_iam_policy_document.flow_logs_assume.json
}

data "aws_iam_policy_document" "flow_logs_publish" {
  statement {
    sid    = "WriteFlowLogsOnly"
    effect = "Allow"

    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]

    resources = ["${aws_cloudwatch_log_group.flow_logs.arn}:*"]
  }
}

resource "aws_iam_role_policy" "flow_logs_publish" {
  name   = "${local.name_prefix}-compute-db-flow-logs-publish"
  role   = aws_iam_role.flow_logs.id
  policy = data.aws_iam_policy_document.flow_logs_publish.json
}

resource "aws_flow_log" "compute_db" {
  vpc_id               = aws_vpc.compute_db.id
  traffic_type         = "ALL"
  log_destination_type = "cloud-watch-logs"
  log_destination      = aws_cloudwatch_log_group.flow_logs.arn
  iam_role_arn         = aws_iam_role.flow_logs.arn
}

resource "aws_default_security_group" "lockdown" {
  vpc_id = aws_vpc.compute_db.id
}

# Zero-Inbound EC2 Security Group (NO port 22 SSH! Outbound HTTPS to VPC + PostgreSQL to RDS SG)
resource "aws_security_group" "zero_ssh_ec2" {
  name        = "${local.name_prefix}-zero-ssh-ec2-sg"
  description = "Zero inbound ports! Managed via outbound HTTPS SSM Session Manager only"
  vpc_id      = aws_vpc.compute_db.id
}

resource "aws_security_group" "rds_postgres" {
  name        = "${local.name_prefix}-rds-postgres-sg"
  description = "Isolated PostgreSQL SG accepting 5432 strictly from Zero-SSH EC2 SG"
  vpc_id      = aws_vpc.compute_db.id
}

resource "aws_vpc_security_group_egress_rule" "ec2_to_ssm_endpoints" {
  security_group_id = aws_security_group.zero_ssh_ec2.id
  description       = "Allow outbound HTTPS 443 within VPC for SSM PrivateLink endpoints"
  cidr_ipv4         = aws_vpc.compute_db.cidr_block
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "ec2_to_rds" {
  security_group_id            = aws_security_group.zero_ssh_ec2.id
  description                  = "Allow outbound PostgreSQL 5432 strictly to RDS Security Group"
  referenced_security_group_id = aws_security_group.rds_postgres.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "rds_from_ec2" {
  security_group_id            = aws_security_group.rds_postgres.id
  description                  = "Accept PostgreSQL 5432 strictly from Zero-SSH EC2 Security Group"
  referenced_security_group_id = aws_security_group.zero_ssh_ec2.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
}
