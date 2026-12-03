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

scan: ## Run Trivy IaC scan and TFLint (zero HIGH/CRITICAL allowed)
	trivy config --severity HIGH,CRITICAL --exit-code 1 .
	tflint --config="$(CURDIR)/../../.tflint.hcl"

plan: ## Preview infrastructure changes against LocalStack
	terraform plan

apply: ## Deploy Lab 03 to LocalStack
	terraform apply -auto-approve

destroy: ## Tear down Lab 03 resources
	terraform destroy -auto-approve

verify: ## Empirically verify GitHub OIDC Provider, Plan/Apply Roles, Trust Policies & TF State Bucket
	@echo "==> IAM OIDC Identity Providers:"
	@$(AWS_CLI) iam list-open-id-connect-providers --output table
	@echo "==> GitHub Actions Read-Only PLAN Role & Permission Boundary:"
	@$(AWS_CLI) iam get-role --role-name aws-lab-sandbox-github-oidc-plan --query 'Role.{RoleName:RoleName,Arn:Arn,Boundary:PermissionsBoundary.PermissionsBoundaryArn}' --output table
	@echo "==> GitHub Actions Protected APPLY Role & Permission Boundary:"
	@$(AWS_CLI) iam get-role --role-name aws-lab-sandbox-github-oidc-apply --query 'Role.{RoleName:RoleName,Arn:Arn,Boundary:PermissionsBoundary.PermissionsBoundaryArn}' --output table
	@echo "==> Protected APPLY Role Trust Policy (Notice Exact sub Claim — PRs Blocked!):"
	@$(AWS_CLI) iam get-role --role-name aws-lab-sandbox-github-oidc-apply --query 'Role.AssumeRolePolicyDocument' --output json
	@echo "==> Terraform Remote State Bucket Encryption:"
	@$(AWS_CLI) s3api get-bucket-encryption --bucket aws-lab-sandbox-tf-state-000000000000 --output json
