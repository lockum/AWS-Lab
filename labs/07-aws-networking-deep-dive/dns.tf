# =============================================================================
# Split-Horizon Internal DNS: Route 53 Private Hosted Zone
# Attached to BOTH Workload VPC and Shared Services VPC so microservices resolve
# friendly internal FQDNs (e.g., argocd.internal.aws-lab.local) across VPCs
# while remaining 100% invisible on public internet DNS!
# =============================================================================
resource "aws_route53_zone" "internal" {
  name    = var.private_dns_zone
  comment = "Split-horizon private hosted zone shared across Workload and Shared Services VPCs"

  vpc {
    vpc_id = aws_vpc.workload.id
  }

  vpc {
    vpc_id = aws_vpc.shared_services.id
  }

  tags = {
    Name = "${local.name_prefix}-private-dns-zone"
  }
}

resource "aws_route53_record" "argocd_hub" {
  zone_id = aws_route53_zone.internal.zone_id
  name    = "argocd.${var.private_dns_zone}"
  type    = "A"
  ttl     = 60
  records = ["10.40.11.10"]
}

resource "aws_route53_record" "vault_hub" {
  zone_id = aws_route53_zone.internal.zone_id
  name    = "vault.${var.private_dns_zone}"
  type    = "A"
  ttl     = 60
  records = ["10.40.12.10"]
}

resource "aws_route53_record" "postgres_primary" {
  zone_id = aws_route53_zone.internal.zone_id
  name    = "db.${var.private_dns_zone}"
  type    = "A"
  ttl     = 60
  records = ["10.30.21.50"]
}
