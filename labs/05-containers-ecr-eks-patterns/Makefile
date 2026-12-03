SHELL := /bin/bash
.PHONY: init validate scan plan apply destroy verify help

LOCALSTACK_ENDPOINT ?= http://localhost:4566
AWS_REGION          ?= eu-central-1
AWS_CLI              = AWS_PAGER="" AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=$(AWS_REGION) aws --endpoint-url=$(LOCALSTACK_ENDPOINT)

help: ## Show lab targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-12s\033[0m %s\n", $$1, $$2}'

init: ## Initialize Terraform providers
	terraform init

validate: ## Check formatting and Terraform syntax
	terraform fmt -check
	terraform validate

scan: ## Run Trivy IaC scan (including real-AWS ECR/EKS & K8s YAML!) and TFLint
	trivy config --severity HIGH,CRITICAL --exit-code 1 --tf-vars environments/prod.tfvars.example .
	tflint --config="$(CURDIR)/../../.tflint.hcl"

plan: ## Preview infrastructure changes against LocalStack
	terraform plan

apply: ## Deploy Lab 05 to LocalStack
	terraform apply -auto-approve

destroy: ## Tear down Lab 05 resources
	terraform destroy -auto-approve

verify: ## Empirically verify EKS Pod Identity Role, Classic IRSA Role + OIDC, Permission Boundary & Pod Secrets
	@echo "==> EKS OIDC Identity Provider (Used by Classic IRSA):"
	@$(AWS_CLI) iam list-open-id-connect-providers --output table
	@echo "==> Pattern A — Modern EKS Pod Identity IAM Role (Trusts pods.eks.amazonaws.com):"
	@$(AWS_CLI) iam get-role --role-name aws-lab-sandbox-eks-pod-identity-app --query 'Role.{RoleName:RoleName,Boundary:PermissionsBoundary.PermissionsBoundaryArn,Trust:AssumeRolePolicyDocument}' --output json
	@echo "==> Pattern B — Classic IRSA IAM Role (Pinned to system:serviceaccount:platform:payments-api):"
	@$(AWS_CLI) iam get-role --role-name aws-lab-sandbox-eks-irsa-app --query 'Role.{RoleName:RoleName,Boundary:PermissionsBoundary.PermissionsBoundaryArn,Trust:AssumeRolePolicyDocument}' --output json
	@echo "==> CI Publisher & Node Image Puller Roles:"
	@$(AWS_CLI) iam list-roles --query 'Roles[?contains(RoleName, `ecr`) || contains(RoleName, `eks`)].{RoleName:RoleName,MaxSession:MaxSessionDuration}' --output table
	@echo "==> Encrypted Pod SSM Parameter (Consumed by payments-api Pod):"
	@$(AWS_CLI) ssm get-parameter --name /platform/aws-lab-sandbox/payments-api/db-host --with-decryption --query 'Parameter.{Name:Name,Type:Type,Value:Value}' --output table
