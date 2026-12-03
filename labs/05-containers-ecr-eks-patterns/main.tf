data "aws_caller_identity" "current" {}

locals {
  name_prefix  = "${var.project_name}-${var.environment}"
  account_id   = var.use_localstack ? "000000000000" : data.aws_caller_identity.current.account_id
  ecr_repo     = "${local.name_prefix}/payments-api"
  eks_oidc_url = "oidc.eks.${var.aws_region}.amazonaws.com/id/EXAMPLED539D4633E53DE1B71EXAMPLE"
}

# =============================================================================
# 1. Production-Hardened Amazon ECR Private Container Registry
#    Note: In LocalStack 4.2 Community, ECR returns HTTP 501 (Pro feature),
#    while in real AWS Free Tier you get 500 MB/month free.
#    Gated by `!var.use_localstack` so LocalStack Community runs 100% cleanly!
# =============================================================================
resource "aws_ecr_repository" "payments_api" {
  count                = var.use_localstack ? 0 : 1
  name                 = local.ecr_repo
  image_tag_mutability = "IMMUTABLE"
  force_delete         = var.environment == "sandbox"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "KMS"
    kms_key         = aws_kms_key.containers.arn
  }

  tags = {
    Name = "${local.name_prefix}-payments-api-ecr"
  }
}

data "aws_iam_policy_document" "ecr_repo_policy" {
  statement {
    sid    = "AllowPushOnlyFromCIPublisherRole"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = [aws_iam_role.ecr_ci_publisher.arn]
    }

    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:CompleteLayerUpload",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart"
    ]
  }

  statement {
    sid    = "AllowPullOnlyFromEKSNodeRole"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = [aws_iam_role.eks_node_puller.arn]
    }

    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer"
    ]
  }
}

resource "aws_ecr_repository_policy" "payments_api" {
  count      = var.use_localstack ? 0 : 1
  repository = aws_ecr_repository.payments_api[0].name
  policy     = data.aws_iam_policy_document.ecr_repo_policy.json
}

resource "aws_ecr_lifecycle_policy" "payments_api" {
  count      = var.use_localstack ? 0 : 1
  repository = aws_ecr_repository.payments_api[0].name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged dangling images after 7 days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }
        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 2
        description  = "Keep last 30 immutable release images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["v"]
          countType     = "imageCountMoreThan"
          countNumber   = 30
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}

# =============================================================================
# 2. Encrypted App Config in SSM Parameter Store (Consumed by K8s Pod Roles)
# =============================================================================
resource "aws_ssm_parameter" "payments_db_host" {
  name        = "/platform/${local.name_prefix}/${var.k8s_service_account}/db-host"
  description = "Encrypted database hostname consumed by the payments-api Kubernetes pod"
  type        = "SecureString"
  key_id      = aws_kms_key.containers.arn
  value       = "postgres.private-data.aws-lab.internal:5432"

  tags = {
    Name = "${local.name_prefix}-payments-db-host"
  }
}
