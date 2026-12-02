SHELL := /bin/bash
.PHONY: init validate scan plan apply destroy verify help

LOCALSTACK_ENDPOINT ?= http://localhost:4566
AWS_REGION          ?= eu-central-1
AWS_CLI              = AWS_PAGER="" AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=$(AWS_REGION) aws --endpoint-url=$(LOCALSTACK_ENDPOINT)
DATA_BUCKET          = aws-lab-sandbox-secure-data-000000000000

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

apply: ## Deploy Lab 02 to LocalStack
	terraform apply -auto-approve

destroy: ## Tear down Lab 02 resources
	terraform destroy -auto-approve

verify: ## Empirically verify KMS CMKs, hardened S3, Secrets Manager, and SSM Parameter Store
	@echo "==> KMS Customer Managed Key Aliases:"
	@$(AWS_CLI) kms list-aliases --query 'Aliases[?starts_with(AliasName, `alias/aws-lab-sandbox-s`)].{Alias:AliasName,KeyId:TargetKeyId}' --output table
	@echo "==> S3 Public Access Block on Secure Data Bucket:"
	@$(AWS_CLI) s3api get-public-access-block --bucket $(DATA_BUCKET) --output table
	@echo "==> S3 SSE-KMS Encryption Config:"
	@$(AWS_CLI) s3api get-bucket-encryption --bucket $(DATA_BUCKET) --output json
	@echo "==> Secrets Manager Secret Metadata & Value (LocalStack Demo):"
	@$(AWS_CLI) secretsmanager get-secret-value --secret-id aws-lab-sandbox/app/db-credentials --query '{Name:Name,SecretString:SecretString}' --output table
	@echo "==> SSM Parameter Store (Decrypted SecureString):"
	@$(AWS_CLI) ssm get-parameter --name /platform/aws-lab-sandbox/app/api-endpoint --with-decryption --query 'Parameter.{Name:Name,Type:Type,Value:Value}' --output table
