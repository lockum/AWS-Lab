SHELL := /bin/bash
.PHONY: init validate scan plan apply destroy verify test-drift help

LOCALSTACK_ENDPOINT ?= http://localhost:4566
AWS_REGION          ?= eu-central-1
AWS_CLI              = AWS_PAGER="" AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=$(AWS_REGION) aws --endpoint-url=$(LOCALSTACK_ENDPOINT)
MONITORED_BUCKET     = aws-lab-sandbox-monitored-assets-000000000000
LAMBDA_NAME          = aws-lab-sandbox-s3-public-remediator

help: ## Show lab targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-14s\033[0m %s\n", $$1, $$2}'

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

apply: ## Deploy Lab 04 to LocalStack
	terraform apply -auto-approve

destroy: ## Tear down Lab 04 resources
	terraform destroy -auto-approve

verify: ## Inspect EventBridge Rule, Lambda Remediator, SNS Topic, SQS DLQ, and Monitored Bucket
	@echo "==> EventBridge Drift Detection Rule:"
	@$(AWS_CLI) events describe-rule --name aws-lab-sandbox-s3-public-drift-rule --query '{Name:Name,State:State,EventPattern:EventPattern}' --output table
	@echo "==> Auto-Remediation Lambda Function:"
	@$(AWS_CLI) lambda get-function-configuration --function-name $(LAMBDA_NAME) --query '{FunctionName:FunctionName,Runtime:Runtime,Tracing:TracingConfig.Mode,DLQ:DeadLetterConfig.TargetArn}' --output table
	@echo "==> Encrypted SNS Security Alert Topic & SQS DLQ:"
	@$(AWS_CLI) sns list-topics --output table
	@$(AWS_CLI) sqs list-queues --output table
	@echo "==> Monitored S3 Bucket PublicAccessBlock:"
	@$(AWS_CLI) s3api get-public-access-block --bucket $(MONITORED_BUCKET) --output table

test-drift: ## Simulate a rogue admin disabling S3 PublicAccessBlock and watch EventBridge + Lambda auto-fix it!
	@echo "1) [ATTACK SIMULATION] Rogue admin weakens PublicAccessBlock to FALSE..."
	@$(AWS_CLI) s3api put-public-access-block --bucket $(MONITORED_BUCKET) \
		--public-access-block-configuration BlockPublicAcls=false,IgnorePublicAcls=false,BlockPublicPolicy=false,RestrictPublicBuckets=false
	@echo "==> Bucket state right after rogue change (INSECURE - all False!):"
	@$(AWS_CLI) s3api get-public-access-block --bucket $(MONITORED_BUCKET) --output table
	@echo "2) [EVENTBRIDGE DRIFT EVENT] Emitting S3 PutBucketPublicAccessBlock event..."
	@$(AWS_CLI) events put-events --entries '[{"Source":"custom.aws-lab.security","DetailType":"S3 Drift Simulation","Detail":"{\"eventName\":\"PutBucketPublicAccessBlock\",\"requestParameters\":{\"bucketName\":\"$(MONITORED_BUCKET)\"}}"}]'
	@sleep 4
	@echo "3) [AUTO-REMEDIATED!] Checking bucket state after EventBridge -> Lambda execution:"
	@$(AWS_CLI) s3api get-public-access-block --bucket $(MONITORED_BUCKET) --output table
