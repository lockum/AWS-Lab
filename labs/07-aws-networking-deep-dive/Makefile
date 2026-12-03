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

scan: ## Run Trivy IaC scan (including real-AWS ALB, Transit Gateway & BGP VPN!) and TFLint
	trivy config --severity HIGH,CRITICAL --exit-code 1 --tf-vars environments/prod.tfvars.example .
	tflint --config="$(CURDIR)/../../.tflint.hcl"

plan: ## Preview infrastructure changes against LocalStack
	terraform plan

apply: ## Deploy Lab 07 Multi-VPC & Route 53 Topology to LocalStack
	terraform apply -auto-approve

destroy: ## Tear down Lab 07 resources
	terraform destroy -auto-approve

verify: ## Empirically inspect Multi-VPC IPAM, 3-Tier Subnets, IGW, VPC Peering Routes & Route 53 DNS
	@echo "==> Multi-VPC IPAM (Workload 10.30.0.0/16 & Shared Hub 10.40.0.0/16):"
	@$(AWS_CLI) ec2 describe-vpcs --query 'Vpcs[?CidrBlock!=`172.31.0.0/16`].{VpcId:VpcId,Cidr:CidrBlock,Name:Tags[?Key==`Name`]|[0].Value}' --output table
	@echo "==> Internet Gateway (Attached Strictly to Public Edge Tier):"
	@$(AWS_CLI) ec2 describe-internet-gateways --query 'InternetGateways[].{IgwId:InternetGatewayId,AttachedVpc:Attachments[0].VpcId}' --output table
	@echo "==> Active VPC Peering Connection (Workload <-> Shared Services Hub):"
	@$(AWS_CLI) ec2 describe-vpc-peering-connections --query 'VpcPeeringConnections[].{PeeringId:VpcPeeringConnectionId,Requester:RequesterVpcInfo.CidrBlock,Accepter:AccepterVpcInfo.CidrBlock,Status:Status.Code}' --output table
	@echo "==> Cross-VPC Route Tables (Notice Return Routes & Air-Gapped Data Tier!):"
	@$(AWS_CLI) ec2 describe-route-tables --query 'RouteTables[?length(Tags)>`0`].{RouteTable:Tags[?Key==`Name`]|[0].Value,Destinations:join(`, `, Routes[].DestinationCidrBlock)}' --output table
	@echo "==> Route 53 Split-Horizon Private Hosted Zone & Internal Records:"
	@ZONE_ID=$$($(AWS_CLI) route53 list-hosted-zones-by-name --dns-name internal.aws-lab.local --query 'HostedZones[0].Id' --output text); \
	$(AWS_CLI) route53 list-resource-record-sets --hosted-zone-id "$$ZONE_ID" --query 'ResourceRecordSets[?Type==`A`].{FQDN:Name,Type:Type,PrivateIP:ResourceRecords[0].Value}' --output table
