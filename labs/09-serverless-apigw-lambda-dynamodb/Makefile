SHELL := /bin/bash
.PHONY: init validate scan plan apply destroy verify test-api help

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

apply: ## Deploy Lab 09 Serverless Stack to LocalStack
	terraform apply -auto-approve

destroy: ## Tear down Lab 09 resources
	terraform destroy -auto-approve

verify: ## Inspect DynamoDB PITR & Encryption, Lambda Function, and API Gateway REST API
	@echo "==> DynamoDB Table (PAY_PER_REQUEST + KMS Encryption):"
	@$(AWS_CLI) dynamodb describe-table --table-name aws-lab-sandbox-orders --query 'Table.{Name:TableName,Billing:BillingModeSummary.BillingMode,Status:TableStatus,KMS:SSEDescription.KMSMasterKeyArn}' --output table
	@echo "==> DynamoDB Point-in-Time Recovery (35-Day Continuous Backup):"
	@$(AWS_CLI) dynamodb describe-continuous-backups --table-name aws-lab-sandbox-orders --query 'ContinuousBackupsDescription.PointInTimeRecoveryDescription' --output table
	@echo "==> API Gateway REST API:"
	@$(AWS_CLI) apigateway get-rest-apis --query 'items[].{Id:id,Name:name}' --output table

test-api: ## Send live HTTP POST & GET requests through API Gateway -> Lambda -> DynamoDB!
	@URL=$$(terraform output -raw localstack_orders_url); \
	echo "1) POST $$URL"; \
	curl -sf -X POST "$$URL" -H "Content-Type: application/json" -d '{"item":"zero-trust-architecture"}' | python3 -m json.tool; \
	echo "2) GET $$URL"; \
	curl -sf "$$URL" | python3 -m json.tool
