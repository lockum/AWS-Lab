data "aws_caller_identity" "current" {}

locals {
  name_prefix = "${var.project_name}-${var.environment}"
  account_id  = var.use_localstack ? "000000000000" : data.aws_caller_identity.current.account_id
}

# -----------------------------------------------------------------------------
# Production 3-AZ Zero-Trust VPC (No Internet Gateway, No NAT Gateway = $0/hr)
# - 3 Availability Zones for true High Availability & quorum (EKS/etcd/RDS)
# - 2 Private Tiers: App/Compute Tier + Isolated Data Tier
# - Per-AZ Route Tables to prevent cross-AZ blast radius and cross-AZ traffic fees
# -----------------------------------------------------------------------------
resource "aws_vpc" "zero_trust" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${local.name_prefix}-ha-vpc"
  }
}

# Tier 1: Private App / Compute Subnets (3 AZs) — EKS nodes, internal APIs, workers
resource "aws_subnet" "private_app" {
  count = length(var.availability_zones)

  vpc_id                  = aws_vpc.zero_trust.id
  cidr_block              = var.private_app_subnet_cidrs[count.index]
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name                              = "${local.name_prefix}-private-app-${var.availability_zones[count.index]}"
    Tier                              = "private-app"
    "kubernetes.io/role/internal-elb" = "1"
  }
}

# Tier 2: Isolated Data Subnets (3 AZs) — RDS, ElastiCache, stateful backends
resource "aws_subnet" "private_data" {
  count = length(var.availability_zones)

  vpc_id                  = aws_vpc.zero_trust.id
  cidr_block              = var.private_data_subnet_cidrs[count.index]
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name = "${local.name_prefix}-private-data-${var.availability_zones[count.index]}"
    Tier = "private-data"
  }
}

# Per-AZ Route Tables for App Tier (HA isolation: AZ failure stays contained)
resource "aws_route_table" "private_app" {
  count  = length(var.availability_zones)
  vpc_id = aws_vpc.zero_trust.id

  tags = {
    Name = "${local.name_prefix}-private-app-rt-${var.availability_zones[count.index]}"
    Tier = "private-app"
  }
}

resource "aws_route_table_association" "private_app" {
  count = length(var.availability_zones)

  subnet_id      = aws_subnet.private_app[count.index].id
  route_table_id = aws_route_table.private_app[count.index].id
}

# Dedicated Route Table for Isolated Data Tier (strictly VPC-local + Gateway Endpoints)
resource "aws_route_table" "private_data" {
  vpc_id = aws_vpc.zero_trust.id

  tags = {
    Name = "${local.name_prefix}-private-data-rt"
    Tier = "private-data"
  }
}

resource "aws_route_table_association" "private_data" {
  count = length(var.availability_zones)

  subnet_id      = aws_subnet.private_data[count.index].id
  route_table_id = aws_route_table.private_data.id
}

# -----------------------------------------------------------------------------
# FREE Gateway VPC Endpoints (S3 & DynamoDB)
# Attached to all per-AZ app route tables + data route table.
# Replaces NAT Gateways ($0/hr) and enforces anti-exfiltration policies.
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "s3_endpoint_policy" {
  statement {
    sid    = "AllowOnlyAccountPrincipalsOverTLS"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.account_id}:root"]
    }

    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:ListBucket"
    ]

    resources = [
      "arn:aws:s3:::${local.name_prefix}-*",
      "arn:aws:s3:::${local.name_prefix}-*/*"
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["true"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.zero_trust.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = concat(aws_route_table.private_app[*].id, [aws_route_table.private_data.id])
  policy            = data.aws_iam_policy_document.s3_endpoint_policy.json

  tags = {
    Name = "${local.name_prefix}-s3-gateway-endpoint"
  }
}

data "aws_iam_policy_document" "dynamodb_endpoint_policy" {
  statement {
    sid    = "AllowOnlyAccountDynamoDBAccess"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.account_id}:root"]
    }

    actions = [
      "dynamodb:GetItem",
      "dynamodb:PutItem",
      "dynamodb:UpdateItem",
      "dynamodb:DeleteItem",
      "dynamodb:Query"
    ]

    resources = [
      "arn:aws:dynamodb:${var.aws_region}:${local.account_id}:table/${local.name_prefix}-*"
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = aws_vpc.zero_trust.id
  service_name      = "com.amazonaws.${var.aws_region}.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = concat(aws_route_table.private_app[*].id, [aws_route_table.private_data.id])
  policy            = data.aws_iam_policy_document.dynamodb_endpoint_policy.json

  tags = {
    Name = "${local.name_prefix}-dynamodb-gateway-endpoint"
  }
}

# -----------------------------------------------------------------------------
# VPC Flow Logs (Encrypted with KMS CMK — Network Audit Trail)
# -----------------------------------------------------------------------------
resource "aws_cloudwatch_log_group" "vpc_flow_logs" {
  name              = "/aws/vpc/${local.name_prefix}-flow-logs"
  retention_in_days = var.flow_log_retention_days
  kms_key_id        = aws_kms_key.foundations.arn

  tags = {
    Name = "${local.name_prefix}-vpc-flow-logs"
  }
}

resource "aws_flow_log" "zero_trust" {
  vpc_id               = aws_vpc.zero_trust.id
  traffic_type         = "ALL"
  log_destination_type = "cloud-watch-logs"
  log_destination      = aws_cloudwatch_log_group.vpc_flow_logs.arn
  iam_role_arn         = aws_iam_role.vpc_flow_logs.arn

  tags = {
    Name = "${local.name_prefix}-vpc-flow-log"
  }
}
