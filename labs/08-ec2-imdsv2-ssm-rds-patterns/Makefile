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

scan: ## Run Trivy IaC scan (including real-AWS Multi-AZ RDS PostgreSQL!) and TFLint
	trivy config --severity HIGH,CRITICAL --exit-code 1 --tf-vars environments/prod.tfvars.example .
	tflint --config="$(CURDIR)/../../.tflint.hcl"

plan: ## Preview infrastructure changes against LocalStack
	terraform plan

apply: ## Deploy Lab 08 Zero-SSH EC2 + IAM DB Auth stack to LocalStack
	terraform apply -auto-approve

destroy: ## Tear down Lab 08 resources
	terraform destroy -auto-approve

verify: ## Empirically verify Zero-SSH EC2 IMDSv2 enforcement, 0 Inbound Ports & RDS IAM Auth Policy
	@echo "==> Hardened EC2 Instance (IMDSv2 Required, HopLimit=1, No Public IP, No SSH Key):"
	@$(AWS_CLI) ec2 describe-instances --filters "Name=instance-state-name,Values=running" --query 'Reservations[].Instances[].{InstanceId:InstanceId,PrivateIP:PrivateIpAddress,KeyName:KeyName,IMDSv2Tokens:MetadataOptions.HttpTokens,HopLimit:MetadataOptions.HttpPutResponseHopLimit}' --output table
	@echo "==> EC2 Security Group Inbound Rules (Expect Empty — Zero Open Ports!):"
	@$(AWS_CLI) ec2 describe-security-groups --filters "Name=group-name,Values=aws-lab-sandbox-zero-ssh-ec2-sg" --query 'SecurityGroups[].{GroupName:GroupName,InboundRulesCount:length(IpPermissions),OutboundRulesCount:length(IpPermissionsEgress)}' --output table
	@echo "==> EC2 IAM Instance Profile & Passwordless RDS Auth Role:"
	@$(AWS_CLI) iam get-role --role-name aws-lab-sandbox-ec2-ssm-rds-role --query 'Role.{RoleName:RoleName,Arn:Arn}' --output table
