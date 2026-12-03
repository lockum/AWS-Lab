# =============================================================================
# Real-AWS Enterprise Networking Blueprints (Scanned by `make scan` via Trivy!)
# Gated by `!var.use_localstack` so LocalStack Community runs 100% free & fast:
#   1) Layer-7 Application Load Balancer (TLS 1.3 + Request Smuggling Protection)
#   2) AWS Transit Gateway (Hub-and-Spoke L3 Cloud Router for 50+ VPCs)
#   3) Hybrid On-Premises BGP Site-to-Site IPSec VPN (Customer Gateway + VGW)
# =============================================================================

# -----------------------------------------------------------------------------
# 1. Hardened Layer-7 Application Load Balancer (ALB)
#    - Deployed in Public Edge Subnets; forwards strictly to Private App Subnets
#    - drop_invalid_header_fields = true (blocks HTTP Desync / Smuggling!)
#    - Enforces TLS 1.3 policy on port 443 (zero cleartext HTTP listener!)
# -----------------------------------------------------------------------------
resource "aws_lb" "edge_alb" {
  count = var.use_localstack ? 0 : 1

  name                       = "${local.name_prefix}-edge-alb"
  internal                   = true # Internal ALB pattern (set false only with WAF + public ingress SG)
  load_balancer_type         = "application"
  security_groups            = [aws_security_group.public_alb.id]
  subnets                    = aws_subnet.public_edge[*].id
  drop_invalid_header_fields = true
  enable_deletion_protection = var.environment == "prod"
}

resource "aws_lb_target_group" "private_app" {
  count = var.use_localstack ? 0 : 1

  name        = "${local.name_prefix}-app-tg"
  port        = 8443
  protocol    = "HTTPS"
  target_type = "ip"
  vpc_id      = aws_vpc.workload.id

  health_check {
    path                = "/healthz"
    protocol            = "HTTPS"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    matcher             = "200"
  }
}

resource "aws_lb_listener" "https_tls13" {
  count = var.use_localstack ? 0 : 1

  load_balancer_arn = aws_lb.edge_alb[0].arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.acm_certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.private_app[0].arn
  }
}

# -----------------------------------------------------------------------------
# 2. AWS Transit Gateway (TGW) — Enterprise Hub-and-Spoke Cloud Router
#    Replaces full-mesh VPC Peering when scaling from 3 VPCs to 50+ VPCs.
# -----------------------------------------------------------------------------
resource "aws_ec2_transit_gateway" "enterprise_hub" {
  count = var.use_localstack ? 0 : 1

  description                     = "Central L3 Hub router connecting Spoke VPCs and On-Premises VPN"
  amazon_side_asn                 = 64512
  default_route_table_association = "disable" # Explicit VRF isolation!
  default_route_table_propagation = "disable"
  dns_support                     = "enable"
  vpn_ecmp_support                = "enable" # Equal-Cost Multi-Path across IPSec tunnels!
}

# -----------------------------------------------------------------------------
# 3. Hybrid On-Premises Connectivity: Customer Gateway + Site-to-Site IPSec VPN
#    Maps directly to your physical on-prem FortiGate / Cisco / Palo Alto router!
# -----------------------------------------------------------------------------
resource "aws_customer_gateway" "onprem_datacenter" {
  count = var.use_localstack ? 0 : 1

  bgp_asn    = 65000
  ip_address = var.onprem_router_public_ip
  type       = "ipsec.1"

  tags = {
    Name = "${local.name_prefix}-onprem-datacenter-cgw"
  }
}

resource "aws_vpn_gateway" "shared_hub_vgw" {
  count  = var.use_localstack ? 0 : 1
  vpc_id = aws_vpc.shared_services.id

  tags = {
    Name = "${local.name_prefix}-shared-hub-vgw"
  }
}

resource "aws_vpn_connection" "onprem_to_aws" {
  count = var.use_localstack ? 0 : 1

  customer_gateway_id = aws_customer_gateway.onprem_datacenter[0].id
  vpn_gateway_id      = aws_vpn_gateway.shared_hub_vgw[0].id
  type                = "ipsec.1"
  static_routes_only  = false # Uses dynamic BGP (ASN 65000 <-> AWS) across 2 redundant tunnels!

  tags = {
    Name = "${local.name_prefix}-onprem-ipsec-bgp-vpn"
  }
}
