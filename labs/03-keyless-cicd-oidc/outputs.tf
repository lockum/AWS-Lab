output "oidc_provider_arn" {
  description = "ARN of the GitHub Actions IAM OIDC Identity Provider."
  value       = aws_iam_openid_connect_provider.github_actions.arn
}

output "plan_role_arn" {
  description = "ARN of the read-only GitHub Actions OIDC Plan role (set as GitHub Repo Variable AWS_OIDC_ROLE_ARN for read-only plans)."
  value       = aws_iam_role.github_oidc_plan.arn
}

output "apply_role_arn" {
  description = "ARN of the protected GitHub Actions OIDC Apply role (restricted to main branch / production environment)."
  value       = aws_iam_role.github_oidc_apply.arn
}

output "cicd_permission_boundary_arn" {
  description = "ARN of the IAM Permission Boundary capping both OIDC CI/CD roles."
  value       = aws_iam_policy.cicd_permission_boundary.arn
}

output "tf_state_bucket_name" {
  description = "Name of the KMS-encrypted Terraform remote state S3 bucket."
  value       = aws_s3_bucket.tf_state.id
}

output "tf_state_kms_key_arn" {
  description = "ARN of the KMS CMK encrypting Terraform remote state."
  value       = aws_kms_key.tf_state.arn
}
