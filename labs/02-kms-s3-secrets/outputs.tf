output "storage_kms_key_arn" {
  description = "ARN of the dedicated KMS CMK for S3 storage encryption."
  value       = aws_kms_key.storage.arn
}

output "secrets_kms_key_arn" {
  description = "ARN of the dedicated KMS CMK for Secrets Manager & SSM Parameter Store."
  value       = aws_kms_key.secrets.arn
}

output "secure_data_bucket_name" {
  description = "Name of the 5-point hardened S3 data bucket."
  value       = aws_s3_bucket.secure_data.id
}

output "access_logs_bucket_name" {
  description = "Name of the S3 server access logs bucket."
  value       = aws_s3_bucket.access_logs.id
}

output "db_secret_arn" {
  description = "ARN of the Secrets Manager secret."
  value       = aws_secretsmanager_secret.app_db_credentials.arn
}

output "ssm_parameter_name" {
  description = "Name of the KMS-encrypted SSM SecureString parameter."
  value       = aws_ssm_parameter.app_config_endpoint.name
}

output "app_reader_role_arn" {
  description = "ARN of the keyless least-privilege IAM reader role."
  value       = aws_iam_role.app_reader.arn
}
