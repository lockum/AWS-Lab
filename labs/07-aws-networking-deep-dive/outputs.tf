output "workload_vpc_id" {
  description = "ID of the 3-Tier Enterprise Workload VPC (10.30.0.0/16)."
  value       = aws_vpc.workload.id
}

output "shared_services_vpc_id" {
  description = "ID of the Shared Services Hub VPC (10.40.0.0/16)."
  value       = aws_vpc.shared_services.id
}

output "public_edge_subnet_ids" {
  description = "3-AZ Public Edge Subnets (connected to Internet Gateway — Load Balancers only)."
  value       = aws_subnet.public_edge[*].id
}

output "private_app_subnet_ids" {
  description = "3-AZ Private App Subnets (routed to Shared Hub via VPC Peering)."
  value       = aws_subnet.private_app[*].id
}

output "isolated_data_subnet_ids" {
  description = "3-AZ Air-Gapped Data Subnets (no internet route and no peering route)."
  value       = aws_subnet.isolated_data[*].id
}

output "vpc_peering_connection_id" {
  description = "ID of the active VPC Peering connection between Workload VPC and Shared Hub VPC."
  value       = aws_vpc_peering_connection.workload_to_shared.id
}

output "private_hosted_zone_id" {
  description = "Route 53 Split-Horizon Private Hosted Zone ID shared across both VPCs."
  value       = aws_route53_zone.internal.zone_id
}

output "internal_service_fqdns" {
  description = "Internal DNS FQDNs resolving privately across Workload and Shared VPCs."
  value = [
    aws_route53_record.argocd_hub.fqdn,
    aws_route53_record.vault_hub.fqdn,
    aws_route53_record.postgres_primary.fqdn
  ]
}
