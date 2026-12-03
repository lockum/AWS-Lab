# =============================================================================
# Optional Real-AWS Production EKS Blueprint (Guarded by deploy_eks_control_plane)
# Why gated?
#   1) EKS Control Plane is $0.10/hr (~$73/mo) in real AWS (not Free Tier)
#   2) EKS Control Plane is a LocalStack Pro-only service
# Trivy & Terraform Validate STILL scan and verify every security control here!
# =============================================================================
data "aws_iam_policy_document" "eks_cluster_assume" {
  statement {
    sid     = "AllowEKSServiceAssume"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "eks_control_plane" {
  count              = (!var.use_localstack && var.deploy_eks_control_plane) ? 1 : 0
  name               = "${local.name_prefix}-eks-control-plane-role"
  description        = "IAM role for hardened Amazon EKS control plane"
  assume_role_policy = data.aws_iam_policy_document.eks_cluster_assume.json
}

resource "aws_security_group" "eks_control_plane" {
  count       = (!var.use_localstack && var.deploy_eks_control_plane && length(var.eks_private_subnet_ids) >= 2) ? 1 : 0
  name        = "${local.name_prefix}-eks-control-plane-sg"
  description = "Locked-down security group for private EKS API endpoint"
  vpc_id      = "vpc-placeholder"
}

resource "aws_eks_cluster" "hardened" {
  count    = (!var.use_localstack && var.deploy_eks_control_plane && length(var.eks_private_subnet_ids) >= 2) ? 1 : 0
  name     = "${local.name_prefix}-eks"
  role_arn = aws_iam_role.eks_control_plane[0].arn
  version  = "1.32"

  # 1. All 5 Kubernetes Control Plane Audit Logs enabled (CIS EKS Benchmark)
  enabled_cluster_log_types = [
    "api",
    "audit",
    "authenticator",
    "controllerManager",
    "scheduler"
  ]

  # 2. Private-only Kubernetes API Server (never expose K8s API to 0.0.0.0/0!)
  vpc_config {
    subnet_ids              = var.eks_private_subnet_ids
    endpoint_private_access = true
    endpoint_public_access  = false
    security_group_ids      = [aws_security_group.eks_control_plane[0].id]
  }

  # 3. Envelope Encryption of Kubernetes Secrets in etcd using our KMS CMK
  encryption_config {
    provider {
      key_arn = aws_kms_key.containers.arn
    }
    resources = ["secrets"]
  }
}

resource "aws_eks_pod_identity_association" "payments_api" {
  count           = (!var.use_localstack && var.deploy_eks_control_plane && length(var.eks_private_subnet_ids) >= 2) ? 1 : 0
  cluster_name    = aws_eks_cluster.hardened[0].name
  namespace       = var.k8s_namespace
  service_account = var.k8s_service_account
  role_arn        = aws_iam_role.eks_pod_identity_app.arn
}
