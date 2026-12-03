SHELL := /bin/bash
.PHONY: init validate scan plan apply destroy verify help

LOCALSTACK_ENDPOINT ?= http://localhost:4566
AWS_REGION          ?= eu-central-1
AWS_CLI              = AWS_PAGER="" AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=$(AWS_REGION) aws --endpoint-url=$(LOCALSTACK_ENDPOINT)

help: ## Show lab targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-12s\033[0m %s\n", $$1, $$2}'

init: ## Initialize Terraform providers and local child modules
	terraform init

validate: ## Check formatting and Terraform syntax
	terraform fmt -check
	terraform validate

scan: ## Run Trivy IaC scan (evaluating child modules + SCPs!) and TFLint
	trivy config --severity HIGH,CRITICAL --exit-code 1 .
	tflint --config="$(CURDIR)/../../.tflint.hcl"

plan: ## Preview infrastructure changes against LocalStack
	terraform plan

apply: ## Deploy Lab 10 Golden Module S3 Buckets & Compile SCPs
	terraform apply -auto-approve

destroy: ## Tear down Lab 10 resources
	terraform destroy -auto-approve

verify: ## Verify both Golden-Module S3 Buckets & Inspect Compiled AWS Organization SCPs
	@echo "==> Golden Module Bucket #1 (release-artifacts) Public Access Block:"
	@$(AWS_CLI) s3api get-public-access-block --bucket aws-lab-sandbox-release-artifacts-000000000000 --output table
	@echo "==> Golden Module Bucket #2 (dr-backups) Versioning & Encryption:"
	@$(AWS_CLI) s3api get-bucket-versioning --bucket aws-lab-sandbox-dr-backups-000000000000 --output table
	@echo "==> Compiled AWS Organization Region-Lock SCP (Notice Global Service Exemptions):"
	@terraform output -raw compiled_region_lock_scp_json | python3 -m json.tool
	@echo "==> Compiled AWS Organization Baseline Guardrail SCP:"
	@terraform output -raw compiled_baseline_scp_json | python3 -m json.tool
