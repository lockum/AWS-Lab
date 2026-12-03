output "ec2_instance_id" {
  description = "ID of the Zero-SSH, IMDSv2-enforced EC2 instance."
  value       = aws_instance.zero_ssh_app.id
}

output "ec2_imdsv2_http_tokens" {
  description = "Verifies IMDSv2 is strictly required (blocks SSRF credential theft)."
  value       = aws_instance.zero_ssh_app.metadata_options[0].http_tokens
}

output "ec2_ssm_role_arn" {
  description = "ARN of the EC2 role granting SSM Session Manager and RDS IAM DB Auth."
  value       = aws_iam_role.ec2_ssm_rds.arn
}

output "zero_ssh_security_group_id" {
  description = "ID of the EC2 Security Group with ZERO open inbound ports."
  value       = aws_security_group.zero_ssh_ec2.id
}
