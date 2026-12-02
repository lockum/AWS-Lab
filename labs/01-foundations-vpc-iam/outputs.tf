output "vpc_id" {
  description = "ID of the 3-AZ zero-trust HA VPC."
  value       = aws_vpc.zero_trust.id
}

output "private_app_subnet_ids" {
  description = "IDs of the 3-AZ Private App/Compute subnets."
  value       = aws_subnet.private_app[*].id
}

output "private_data_subnet_ids" {
  description = "IDs of the 3-AZ Isolated Data subnets."
  value       = aws_subnet.private_data[*].id
}

output "s3_vpc_endpoint_id" {
  description = "ID of the S3 Gateway VPC Endpoint."
  value       = aws_vpc_endpoint.s3.id
}

output "dynamodb_vpc_endpoint_id" {
  description = "ID of the DynamoDB Gateway VPC Endpoint."
  value       = aws_vpc_endpoint.dynamodb.id
}

output "private_app_security_group_id" {
  description = "ID of the Private App Security Group."
  value       = aws_security_group.private_app.id
}

output "private_data_security_group_id" {
  description = "ID of the Isolated Data Security Group (chained to Private App SG)."
  value       = aws_security_group.private_data.id
}

output "kms_key_arn" {
  description = "ARN of the foundations KMS Customer Managed Key."
  value       = aws_kms_key.foundations.arn
}

output "workload_role_arn" {
  description = "ARN of the keyless IAM workload role protected by a Permission Boundary."
  value       = aws_iam_role.private_workload.arn
}

output "permission_boundary_arn" {
  description = "ARN of the IAM Permission Boundary policy."
  value       = aws_iam_policy.workload_permission_boundary.arn
}
