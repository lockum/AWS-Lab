data "aws_caller_identity" "current" {}

locals {
  name_prefix = "${var.project_name}-${var.environment}"
  account_id  = var.use_localstack ? "000000000000" : data.aws_caller_identity.current.account_id

  # Enterprise IPAM Subnetting inside Workload VPC (10.30.0.0/16):
  #   10.30.1-3.0/24   -> Public Edge Tier (IGW attached — ONLY for ALB/NLB)
  #   10.30.11-13.0/24 -> Private App Tier (Workloads, EKS, Microservices)
  #   10.30.21-23.0/24 -> Isolated Data Tier (RDS, ElastiCache — zero external route)
  public_edge_cidrs   = ["10.30.1.0/24", "10.30.2.0/24", "10.30.3.0/24"]
  private_app_cidrs   = ["10.30.11.0/24", "10.30.12.0/24", "10.30.13.0/24"]
  isolated_data_cidrs = ["10.30.21.0/24", "10.30.22.0/24", "10.30.23.0/24"]

  # Shared Services Hub VPC Subnets (10.40.0.0/16):
  shared_platform_cidrs = ["10.40.11.0/24", "10.40.12.0/24", "10.40.13.0/24"]
}

# =============================================================================
# 1. VPC #1: 3-Tier Enterprise Workload VPC (10.30.0.0/16)
# =============================================================================
resource "aws_vpc" "workload" {
  cidr_block           = var.workload_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${local.name_prefix}-workload-vpc"
    Role = "spoke-workload"
  }
}

# Internet Gateway (IGW) — Edge router for Public Edge Subnets ONLY (Free!)
resource "aws_internet_gateway" "workload" {
  vpc_id = aws_vpc.workload.id

  tags = {
    Name = "${local.name_prefix}-workload-igw"
  }
}

# Tier 1: Public Edge Subnets (3 AZs) — Note map_public_ip_on_launch = false!
# Even in public subnets, never auto-assign public IPs to random ENIs (CIS/Trivy).
resource "aws_subnet" "public_edge" {
  count = length(var.availability_zones)

  vpc_id                  = aws_vpc.workload.id
  cidr_block              = local.public_edge_cidrs[count.index]
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name                     = "${local.name_prefix}-public-edge-${var.availability_zones[count.index]}"
    Tier                     = "public-edge"
    "kubernetes.io/role/elb" = "1"
  }
}

resource "aws_route_table" "public_edge" {
  vpc_id = aws_vpc.workload.id

  tags = {
    Name = "${local.name_prefix}-public-edge-rt"
    Tier = "public-edge"
  }
}

resource "aws_route" "public_internet_igw" {
  route_table_id         = aws_route_table.public_edge.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.workload.id
}

resource "aws_route_table_association" "public_edge" {
  count = length(var.availability_zones)

  subnet_id      = aws_subnet.public_edge[count.index].id
  route_table_id = aws_route_table.public_edge.id
}

# Tier 2: Private App Subnets (3 AZs) + Per-AZ Route Tables
resource "aws_subnet" "private_app" {
  count = length(var.availability_zones)

  vpc_id                  = aws_vpc.workload.id
  cidr_block              = local.private_app_cidrs[count.index]
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name                              = "${local.name_prefix}-private-app-${var.availability_zones[count.index]}"
    Tier                              = "private-app"
    "kubernetes.io/role/internal-elb" = "1"
  }
}

resource "aws_route_table" "private_app" {
  count  = length(var.availability_zones)
  vpc_id = aws_vpc.workload.id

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

# Tier 3: Isolated Data Subnets (3 AZs) — Air-gapped from internet AND peered VPCs!
resource "aws_subnet" "isolated_data" {
  count = length(var.availability_zones)

  vpc_id                  = aws_vpc.workload.id
  cidr_block              = local.isolated_data_cidrs[count.index]
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name = "${local.name_prefix}-isolated-data-${var.availability_zones[count.index]}"
    Tier = "isolated-data"
  }
}

resource "aws_route_table" "isolated_data" {
  vpc_id = aws_vpc.workload.id

  tags = {
    Name = "${local.name_prefix}-isolated-data-rt"
    Tier = "isolated-data"
  }
}

resource "aws_route_table_association" "isolated_data" {
  count = length(var.availability_zones)

  subnet_id      = aws_subnet.isolated_data[count.index].id
  route_table_id = aws_route_table.isolated_data.id
}

# =============================================================================
# 2. VPC #2: Shared Services Hub VPC (10.40.0.0/16 — Argo CD, Vault, Harbor)
# =============================================================================
resource "aws_vpc" "shared_services" {
  cidr_block           = var.shared_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${local.name_prefix}-shared-services-vpc"
    Role = "hub-shared-services"
  }
}

resource "aws_subnet" "shared_platform" {
  count = length(var.availability_zones)

  vpc_id                  = aws_vpc.shared_services.id
  cidr_block              = local.shared_platform_cidrs[count.index]
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name = "${local.name_prefix}-shared-platform-${var.availability_zones[count.index]}"
    Tier = "shared-platform"
  }
}

resource "aws_route_table" "shared_platform" {
  vpc_id = aws_vpc.shared_services.id

  tags = {
    Name = "${local.name_prefix}-shared-platform-rt"
    Tier = "shared-platform"
  }
}

resource "aws_route_table_association" "shared_platform" {
  count = length(var.availability_zones)

  subnet_id      = aws_subnet.shared_platform[count.index].id
  route_table_id = aws_route_table.shared_platform.id
}

# =============================================================================
# 3. Multi-VPC Connectivity: Bidirectional VPC Peering + Mutual Route Entries
#    Notice: ONLY Private App Tier gets a route to Shared Services — Isolated
#    Data Tier has NO route to Shared Services (air-gap preserved!).
# =============================================================================
resource "aws_vpc_peering_connection" "workload_to_shared" {
  vpc_id      = aws_vpc.workload.id
  peer_vpc_id = aws_vpc.shared_services.id
  auto_accept = true

  tags = {
    Name = "${local.name_prefix}-workload-to-shared-pcx"
  }
}

# Forward Route: Workload Private App Subnets (10.30.11-13.0/24) -> Shared VPC (10.40.0.0/16)
resource "aws_route" "app_to_shared_peering" {
  count = length(var.availability_zones)

  route_table_id            = aws_route_table.private_app[count.index].id
  destination_cidr_block    = var.shared_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.workload_to_shared.id
}

# Return Route: Shared Services VPC (10.40.0.0/16) -> Workload VPC (10.30.0.0/16)
# Without a return route, TCP SYN arrives and SYN-ACK drops (classic AWS troubleshooting bug!)
resource "aws_route" "shared_to_workload_peering" {
  route_table_id            = aws_route_table.shared_platform.id
  destination_cidr_block    = var.workload_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.workload_to_shared.id
}
