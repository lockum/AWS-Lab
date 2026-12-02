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

apply: ## Deploy Lab 01 (3-AZ HA) to LocalStack
	terraform apply -auto-approve

destroy: ## Tear down Lab 01 resources
	terraform destroy -auto-approve

verify: ## Empirically inspect deployed 3-AZ VPC, Tiers, Endpoints, KMS, and IAM resources in LocalStack
	@echo "==> VPCs:"
	@$(AWS_CLI) ec2 describe-vpcs --query 'Vpcs[].{VpcId:VpcId,Cidr:CidrBlock}' --output table
	@echo "==> 3-AZ Multi-Tier Subnets (App & Data):"
	@$(AWS_CLI) ec2 describe-subnets --query 'Subnets[].{SubnetId:SubnetId,Cidr:CidrBlock,AZ:AvailabilityZone,PublicIP:MapPublicIpOnLaunch,Tier:Tags[?Key==`Tier`]|[0].Value}' --output table
	@echo "==> Gateway VPC Endpoints (S3 & DynamoDB):"
	@$(AWS_CLI) ec2 describe-vpc-endpoints --query 'VpcEndpoints[].{Id:VpcEndpointId,Service:ServiceName,Type:VpcEndpointType,State:State}' --output table
	@echo "==> IAM Workload Role & Permission Boundary:"
	@$(AWS_CLI) iam get-role --role-name aws-lab-sandbox-private-workload-role --query 'Role.{RoleName:RoleName,Arn:Arn,Boundary:PermissionsBoundary.PermissionsBoundaryArn}' --output table
	@echo "==> KMS Key Alias:"
	@$(AWS_CLI) kms list-aliases --query 'Aliases[?starts_with(AliasName, `alias/aws-lab`)].{Alias:AliasName,KeyId:TargetKeyId}' --output table
