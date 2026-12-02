# -----------------------------------------------------------------------------
# Customer Managed KMS Key (CMK) with Automatic Annual Rotation
# Encrypts CloudWatch VPC Flow Logs (and serves as foundation CMK pattern).
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "kms_key_policy" {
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
    sid    = "AllowCloudWatchLogsEncryption"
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
      test     = "ArnEquals"
      variable = "kms:EncryptionContext:aws:logs:arn"
      values   = ["arn:aws:logs:${var.aws_region}:${local.account_id}:log-group:/aws/vpc/${local.name_prefix}-flow-logs"]
    }
  }
}

resource "aws_kms_key" "foundations" {
  description             = "CMK for ${local.name_prefix} VPC Flow Logs and security foundations"
  deletion_window_in_days = var.kms_deletion_window_days
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.kms_key_policy.json

  tags = {
    Name = "${local.name_prefix}-foundations-cmk"
  }
}

resource "aws_kms_alias" "foundations" {
  name          = "alias/${local.name_prefix}-foundations"
  target_key_id = aws_kms_key.foundations.key_id
}

# -----------------------------------------------------------------------------
# Lock Down the VPC Default Security Group (CIS AWS Benchmark 5.4)
# Ensures no traffic is permitted if a resource accidentally attaches default SG.
# -----------------------------------------------------------------------------
resource "aws_default_security_group" "lockdown" {
  vpc_id = aws_vpc.zero_trust.id

  tags = {
    Name = "${local.name_prefix}-default-sg-locked"
  }
}

# -----------------------------------------------------------------------------
# Tier 1 Security Group: Private App / Compute Workloads
# -----------------------------------------------------------------------------
resource "aws_security_group" "private_app" {
  name        = "${local.name_prefix}-private-app-sg"
  description = "Strict zero-trust security group for private app/compute tier"
  vpc_id      = aws_vpc.zero_trust.id

  tags = {
    Name = "${local.name_prefix}-private-app-sg"
    Tier = "private-app"
  }
}

resource "aws_vpc_security_group_ingress_rule" "app_internal_https" {
  security_group_id = aws_security_group.private_app.id
  description       = "Allow internal HTTPS traffic strictly from within the VPC CIDR"
  cidr_ipv4         = var.vpc_cidr
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "app_to_data_postgres" {
  security_group_id            = aws_security_group.private_app.id
  description                  = "Allow outbound PostgreSQL strictly to the Private Data Security Group"
  referenced_security_group_id = aws_security_group.private_data.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "app_to_s3_gateway" {
  security_group_id = aws_security_group.private_app.id
  description       = "Allow outbound HTTPS strictly to the regional S3 Gateway Endpoint prefix list"
  prefix_list_id    = aws_vpc_endpoint.s3.prefix_list_id
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "app_to_dynamodb_gateway" {
  security_group_id = aws_security_group.private_app.id
  description       = "Allow outbound HTTPS strictly to the regional DynamoDB Gateway Endpoint prefix list"
  prefix_list_id    = aws_vpc_endpoint.dynamodb.prefix_list_id
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

# -----------------------------------------------------------------------------
# Tier 2 Security Group: Isolated Data Tier (RDS / Databases)
# Uses Security Group Chaining: ONLY resources with private_app SG can connect!
# -----------------------------------------------------------------------------
resource "aws_security_group" "private_data" {
  name        = "${local.name_prefix}-private-data-sg"
  description = "Strict security group for isolated data tier (SG-chained to app tier only)"
  vpc_id      = aws_vpc.zero_trust.id

  tags = {
    Name = "${local.name_prefix}-private-data-sg"
    Tier = "private-data"
  }
}

resource "aws_vpc_security_group_ingress_rule" "data_from_app_postgres" {
  security_group_id            = aws_security_group.private_data.id
  description                  = "Allow PostgreSQL (5432) strictly from the Private App Security Group"
  referenced_security_group_id = aws_security_group.private_app.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
}

# -----------------------------------------------------------------------------
# Defense-in-Depth: Stateless Network ACL (NACL) for Isolated Data Subnets
# Only allows PostgreSQL (5432) from the 3 Private App Subnets + return ephemeral ports.
# -----------------------------------------------------------------------------
resource "aws_network_acl" "private_data" {
  vpc_id     = aws_vpc.zero_trust.id
  subnet_ids = aws_subnet.private_data[*].id

  tags = {
    Name = "${local.name_prefix}-private-data-nacl"
    Tier = "private-data"
  }
}

resource "aws_network_acl_rule" "data_ingress_from_app" {
  count = length(var.private_app_subnet_cidrs)

  network_acl_id = aws_network_acl.private_data.id
  rule_number    = 100 + (count.index * 10)
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = var.private_app_subnet_cidrs[count.index]
  from_port      = 5432
  to_port        = 5432
}

resource "aws_network_acl_rule" "data_egress_ephemeral_to_app" {
  count = length(var.private_app_subnet_cidrs)

  network_acl_id = aws_network_acl.private_data.id
  rule_number    = 100 + (count.index * 10)
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = var.private_app_subnet_cidrs[count.index]
  from_port      = 1024
  to_port        = 65535
}
