output "ecr_repository_url" {
  description = "URL of the hardened ECR repository (populated in real AWS; skipped in LocalStack Community)."
  value       = var.use_localstack ? "${local.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com/${local.ecr_repo} (real-aws-only)" : aws_ecr_repository.payments_api[0].repository_url
}

output "ecr_ci_publisher_role_arn" {
  description = "ARN of the keyless CI role allowed to push images to ECR."
  value       = aws_iam_role.ecr_ci_publisher.arn
}

output "eks_pod_identity_role_arn" {
  description = "ARN of the modern EKS Pod Identity role (trusts pods.eks.amazonaws.com)."
  value       = aws_iam_role.eks_pod_identity_app.arn
}

output "eks_irsa_role_arn" {
  description = "ARN of the classic IRSA role (bound strictly to system:serviceaccount:platform:payments-api)."
  value       = aws_iam_role.eks_irsa_app.arn
}

output "eks_oidc_provider_arn" {
  description = "ARN of the EKS OIDC Identity Provider used for IRSA."
  value       = aws_iam_openid_connect_provider.eks_irsa.arn
}

output "containers_kms_key_arn" {
  description = "ARN of the KMS CMK encrypting ECR layers and pod SSM parameters."
  value       = aws_kms_key.containers.arn
}
