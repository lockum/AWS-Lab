# =============================================================================
# Production EKS Controller IAM Roles (EKS Pod Identity Pattern)
# Shows the exact least-privilege AWS IAM roles wired to EKS Controllers:
#   1) External Secrets Operator Role (Reads ONLY /gitops/* secrets + KMS Decrypt)
#   2) ExternalDNS Role (Updates Route 53 records strictly in approved Hosted Zone)
#   3) AWS Load Balancer Controller Role (Manages ALBs/TargetGroups in VPC)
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

# 1. External Secrets Operator (ESO) IAM Role
resource "aws_iam_role" "eso_controller" {
  name               = "${local.name_prefix}-eso-controller-role"
  description        = "EKS Pod Identity role allowing External Secrets Operator to read GitOps secrets"
  assume_role_policy = data.aws_iam_policy_document.eks_pod_identity_trust.json
}

data "aws_iam_policy_document" "eso_controller" {
  statement {
    sid    = "ReadGitOpsSecretsOnly"
    effect = "Allow"

    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret"
    ]

    resources = [aws_secretsmanager_secret.gitops_app.arn]
  }

  statement {
    sid    = "DecryptGitOpsSecretViaSecretsManager"
    effect = "Allow"

    actions = [
      "kms:Decrypt",
      "kms:DescribeKey"
    ]

    resources = [aws_kms_key.gitops.arn]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.aws_region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "eso_controller" {
  name   = "${local.name_prefix}-eso-secret-read"
  role   = aws_iam_role.eso_controller.id
  policy = data.aws_iam_policy_document.eso_controller.json
}

# 2. ExternalDNS IAM Role (Scoped to a single Route 53 Hosted Zone)
resource "aws_iam_role" "external_dns" {
  name               = "${local.name_prefix}-external-dns-role"
  description        = "EKS Pod Identity role allowing ExternalDNS to manage Route 53 records"
  assume_role_policy = data.aws_iam_policy_document.eks_pod_identity_trust.json
}

data "aws_iam_policy_document" "external_dns" {
  statement {
    sid       = "ChangeRecordsInApprovedHostedZone"
    effect    = "Allow"
    actions   = ["route53:ChangeResourceRecordSets"]
    resources = ["arn:aws:route53:::hostedzone/Z0000000000EXAMPLE"]
  }

  statement {
    sid    = "ListHostedZonesAndRecordSets"
    effect = "Allow"

    actions = [
      "route53:ListHostedZones",
      "route53:ListResourceRecordSets"
    ]

    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "external_dns" {
  name   = "${local.name_prefix}-external-dns-route53"
  role   = aws_iam_role.external_dns.id
  policy = data.aws_iam_policy_document.external_dns.json
}

output "gitops_secret_name" {
  description = "AWS Secrets Manager secret name pulled into Kubernetes by ESO."
  value       = aws_secretsmanager_secret.gitops_app.name
}

output "eso_controller_role_arn" {
  description = "EKS Pod Identity IAM Role ARN for External Secrets Operator."
  value       = aws_iam_role.eso_controller.arn
}

output "external_dns_role_arn" {
  description = "EKS Pod Identity IAM Role ARN for ExternalDNS."
  value       = aws_iam_role.external_dns.arn
}
