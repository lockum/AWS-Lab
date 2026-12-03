# =============================================================================
# Network Audit Encryption, CIS Default SG Lockdown & 3-Tier SG Chaining
# =============================================================================
data "aws_iam_policy_document" "networking_cmk_policy" {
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
    sid    = "AllowCloudWatchLogsFlowLogEncryption"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["logs.${var.aws_region}.amazonaws.com"]
    }

    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncryptFrom",
      "kms:ReEncryptTo",
      "kms:GenerateDataKey",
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

resource "aws_kms_key" "networking" {
  description             = "Dedicated CMK for ${local.name_prefix} multi-VPC Flow Logs"
  deletion_window_in_days = var.kms_deletion_window_days
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.networking_cmk_policy.json
}

resource "aws_cloudwatch_log_group" "flow_logs" {
  name              = "/aws/vpc/${local.name_prefix}-multi-vpc-flow-logs"
  retention_in_days = 30
  kms_key_id        = aws_kms_key.networking.arn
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
  name               = "${local.name_prefix}-multi-vpc-flow-logs-role"
  description        = "Role allowing VPC Flow Logs on Workload and Shared VPCs to publish to CloudWatch"
  assume_role_policy = data.aws_iam_policy_document.flow_logs_assume.json
}

data "aws_iam_policy_document" "flow_logs_publish" {
  statement {
    sid    = "WriteFlowLogsOnly"
    effect = "Allow"

    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogStreams"
    ]

    resources = [
      aws_cloudwatch_log_group.flow_logs.arn,
      "${aws_cloudwatch_log_group.flow_logs.arn}:*"
    ]
  }
}

resource "aws_iam_role_policy" "flow_logs_publish" {
  name   = "${local.name_prefix}-multi-vpc-flow-logs-publish"
  role   = aws_iam_role.flow_logs.id
  policy = data.aws_iam_policy_document.flow_logs_publish.json
}

resource "aws_flow_log" "workload" {
  vpc_id               = aws_vpc.workload.id
  traffic_type         = "ALL"
  log_destination_type = "cloud-watch-logs"
  log_destination      = aws_cloudwatch_log_group.flow_logs.arn
  iam_role_arn         = aws_iam_role.flow_logs.arn
}

resource "aws_flow_log" "shared_services" {
  vpc_id               = aws_vpc.shared_services.id
  traffic_type         = "ALL"
  log_destination_type = "cloud-watch-logs"
  log_destination      = aws_cloudwatch_log_group.flow_logs.arn
  iam_role_arn         = aws_iam_role.flow_logs.arn
}

# Lock down Default Security Groups on BOTH VPCs (CIS 5.4)
resource "aws_default_security_group" "workload_lockdown" {
  vpc_id = aws_vpc.workload.id
}

resource "aws_default_security_group" "shared_lockdown" {
  vpc_id = aws_vpc.shared_services.id
}

# -----------------------------------------------------------------------------
# 3-Tier Security Group Chaining: Edge ALB SG -> Private App SG -> Data SG
# -----------------------------------------------------------------------------
resource "aws_security_group" "public_alb" {
  name        = "${local.name_prefix}-public-alb-sg"
  description = "Edge ALB SG accepting HTTPS 443 and forwarding strictly to Private App SG"
  vpc_id      = aws_vpc.workload.id
}

resource "aws_security_group" "private_app" {
  name        = "${local.name_prefix}-net-app-sg"
  description = "Private App SG accepting 8443 strictly from Edge ALB SG and reaching Shared Hub"
  vpc_id      = aws_vpc.workload.id
}

resource "aws_security_group" "isolated_data" {
  name        = "${local.name_prefix}-net-data-sg"
  description = "Isolated Data SG accepting 5432 strictly from Private App SG"
  vpc_id      = aws_vpc.workload.id
}

# ALB -> App SG Chaining (HTTPS 8443)
resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  security_group_id            = aws_security_group.public_alb.id
  description                  = "Forward traffic strictly to Private App Security Group"
  referenced_security_group_id = aws_security_group.private_app.id
  from_port                    = 8443
  to_port                      = 8443
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "app_from_alb" {
  security_group_id            = aws_security_group.private_app.id
  description                  = "Accept traffic strictly from Public Edge ALB Security Group"
  referenced_security_group_id = aws_security_group.public_alb.id
  from_port                    = 8443
  to_port                      = 8443
  ip_protocol                  = "tcp"
}

# App -> Shared Services Hub VPC over Peering (HTTPS 443 to Argo CD / Vault)
resource "aws_vpc_security_group_egress_rule" "app_to_shared_hub" {
  security_group_id = aws_security_group.private_app.id
  description       = "Allow HTTPS 443 over VPC Peering to Shared Services Hub VPC"
  cidr_ipv4         = var.shared_vpc_cidr
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

# App -> Isolated Data SG Chaining (PostgreSQL 5432)
resource "aws_vpc_security_group_egress_rule" "app_to_data" {
  security_group_id            = aws_security_group.private_app.id
  description                  = "Allow PostgreSQL strictly to Isolated Data Security Group"
  referenced_security_group_id = aws_security_group.isolated_data.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "data_from_app" {
  security_group_id            = aws_security_group.isolated_data.id
  description                  = "Accept PostgreSQL strictly from Private App Security Group"
  referenced_security_group_id = aws_security_group.private_app.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
}
