data "aws_caller_identity" "current" {}

data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}

locals {
  name_prefix = "${var.project_name}-${var.environment}"
  account_id  = var.use_localstack ? "000000000000" : data.aws_caller_identity.current.account_id
  azs         = ["${var.aws_region}a", "${var.aws_region}b", "${var.aws_region}c"]
}

# =============================================================================
# 1. Isolated Compute & Database VPC (3 AZs, KMS Flow Logs)
# =============================================================================
resource "aws_vpc" "compute_db" {
  cidr_block           = "10.60.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${local.name_prefix}-compute-db-vpc"
  }
}

resource "aws_subnet" "private_compute" {
  count = 3

  vpc_id                  = aws_vpc.compute_db.id
  cidr_block              = "10.60.${11 + count.index}.0/24"
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name = "${local.name_prefix}-private-compute-${local.azs[count.index]}"
    Tier = "private-compute"
  }
}

resource "aws_subnet" "isolated_db" {
  count = 3

  vpc_id                  = aws_vpc.compute_db.id
  cidr_block              = "10.60.${21 + count.index}.0/24"
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name = "${local.name_prefix}-isolated-db-${local.azs[count.index]}"
    Tier = "isolated-db"
  }
}

# =============================================================================
# 2. Zero-SSH Hardened EC2 Instance (IMDSv2 Required + Encrypted EBS + SSM)
#    - Zero SSH key_name!
#    - Zero inbound Security Group rules (managed via SSM Session Manager)!
#    - IMDSv2 enforced (`http_tokens = "required"`, hop_limit = 1)
#    - Root EBS volume encrypted with dedicated KMS CMK
# =============================================================================
resource "aws_instance" "zero_ssh_app" {
  ami                    = data.aws_ami.amazon_linux_2023.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private_compute[0].id
  vpc_security_group_ids = [aws_security_group.zero_ssh_ec2.id]
  iam_instance_profile   = aws_iam_instance_profile.ec2_ssm_rds.name
  ebs_optimized          = true
  monitoring             = true

  # CRITICAL: Enforce IMDSv2 to block SSRF credential theft (CIS / Capital One lesson)
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    instance_metadata_tags      = "disabled"
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    encrypted             = true
    kms_key_id            = aws_kms_key.compute_db.arn
    delete_on_termination = true
  }

  tags = {
    Name = "${local.name_prefix}-zero-ssh-app-node"
  }
}
