# =============================================================================
# NOTE: Remember our LocalStack 4.2 rule — NO raw ampersands in IAM descriptions!
# =============================================================================

# -----------------------------------------------------------------------------
# 1. Container Workload Permission Boundary
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "containers_boundary" {
  statement {
    sid    = "AllowScopedECRAndPodSecretReads"
    effect = "Allow"

    actions = [
      "ecr:GetAuthorizationToken",
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:CompleteLayerUpload",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
      "ssm:GetParameter",
      "ssm:GetParametersByPath",
      "kms:Decrypt",
      "kms:GenerateDataKey",
      "kms:DescribeKey"
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  statement {
    sid    = "DenyPrivilegeEscalation"
    effect = "Deny"

    actions = [
      "iam:*",
      "organizations:*"
    ]

    resources = ["*"]
  }
}

resource "aws_iam_policy" "containers_boundary" {
  name        = "${local.name_prefix}-containers-boundary"
  description = "Permission boundary capping ECR and Kubernetes Pod IAM roles to approved region"
  policy      = data.aws_iam_policy_document.containers_boundary.json
}

# -----------------------------------------------------------------------------
# 2. CI Image Publisher Role (Pushes Immutable Images to ECR)
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "same_account_sts_trust" {
  statement {
    sid     = "AllowSameAccountSTSAssume"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.account_id}:root"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_iam_role" "ecr_ci_publisher" {
  name                 = "${local.name_prefix}-ecr-ci-publisher"
  description          = "Keyless CI role allowed to push immutable container images to payments-api ECR"
  assume_role_policy   = data.aws_iam_policy_document.same_account_sts_trust.json
  permissions_boundary = aws_iam_policy.containers_boundary.arn
  max_session_duration = 3600
}

# -----------------------------------------------------------------------------
# 3. EKS Worker Node Image Puller Role (Pulls Images from ECR)
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "ec2_node_trust" {
  statement {
    sid     = "AllowEC2WorkerNodes"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "eks_node_puller" {
  name                 = "${local.name_prefix}-eks-node-puller"
  description          = "Least-privilege worker node role for pulling container images from ECR"
  assume_role_policy   = data.aws_iam_policy_document.ec2_node_trust.json
  permissions_boundary = aws_iam_policy.containers_boundary.arn
}

# =============================================================================
# 4. Kubernetes Pod Auth Pattern A: MODERN EKS POD IDENTITY (AWS Recommended!)
#    Trusts pods.eks.amazonaws.com with sts:AssumeRole and sts:TagSession.
#    No per-cluster OIDC provider needed! Reusable across multiple EKS clusters.
# =============================================================================
data "aws_iam_policy_document" "eks_pod_identity_trust" {
  statement {
    sid    = "AllowEKSPodIdentityAgent"
    effect = "Allow"

    actions = [
      "sts:AssumeRole",
      "sts:TagSession"
    ]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_iam_role" "eks_pod_identity_app" {
  name                 = "${local.name_prefix}-eks-pod-identity-app"
  description          = "Modern EKS Pod Identity role for payments-api pod secret access"
  assume_role_policy   = data.aws_iam_policy_document.eks_pod_identity_trust.json
  permissions_boundary = aws_iam_policy.containers_boundary.arn
  max_session_duration = 3600
}

# =============================================================================
# 5. Kubernetes Pod Auth Pattern B: CLASSIC IRSA (IAM Roles for Service Accounts)
#    Uses per-cluster OIDC Provider + exact system:serviceaccount:<ns>:<sa> match.
#    Still widely used in existing production EKS clusters and interviews!
# =============================================================================
resource "aws_iam_openid_connect_provider" "eks_irsa" {
  url            = "https://${local.eks_oidc_url}"
  client_id_list = ["sts.amazonaws.com"]
  thumbprint_list = [
    "9e99a48a9960b14926bb7f3b02e22da2b0ab7280"
  ]

  tags = {
    Name = "${local.name_prefix}-eks-oidc-provider"
  }
}

data "aws_iam_policy_document" "eks_irsa_trust" {
  statement {
    sid     = "AllowExactK8sServiceAccountViaOIDC"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.eks_irsa.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.eks_oidc_url}:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.eks_oidc_url}:sub"
      values   = ["system:serviceaccount:${var.k8s_namespace}:${var.k8s_service_account}"]
    }
  }
}

resource "aws_iam_role" "eks_irsa_app" {
  name                 = "${local.name_prefix}-eks-irsa-app"
  description          = "Classic IRSA role strictly bound to system:serviceaccount:${var.k8s_namespace}:${var.k8s_service_account}"
  assume_role_policy   = data.aws_iam_policy_document.eks_irsa_trust.json
  permissions_boundary = aws_iam_policy.containers_boundary.arn
  max_session_duration = 3600
}

# -----------------------------------------------------------------------------
# Shared Least-Privilege Pod Policy (Reads ONLY payments-api SSM parameters)
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "pod_secret_reader" {
  statement {
    sid    = "ReadOnlyOwnServiceSSMParameters"
    effect = "Allow"

    actions = [
      "ssm:GetParameter",
      "ssm:GetParametersByPath"
    ]

    resources = [
      "arn:aws:ssm:${var.aws_region}:${local.account_id}:parameter/platform/${local.name_prefix}/${var.k8s_service_account}/*"
    ]
  }

  statement {
    sid    = "DecryptSSMParameterViaSSMServiceOnly"
    effect = "Allow"

    actions = [
      "kms:Decrypt",
      "kms:DescribeKey"
    ]

    resources = [aws_kms_key.containers.arn]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["ssm.${var.aws_region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_policy" "pod_secret_reader" {
  name        = "${local.name_prefix}-pod-secret-reader"
  description = "Least-privilege policy allowing payments-api pod to read only its own SSM config"
  policy      = data.aws_iam_policy_document.pod_secret_reader.json
}

resource "aws_iam_role_policy_attachment" "pod_identity_attach" {
  role       = aws_iam_role.eks_pod_identity_app.name
  policy_arn = aws_iam_policy.pod_secret_reader.arn
}

resource "aws_iam_role_policy_attachment" "irsa_attach" {
  role       = aws_iam_role.eks_irsa_app.name
  policy_arn = aws_iam_policy.pod_secret_reader.arn
}
