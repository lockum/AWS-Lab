SHELL := /bin/bash
.PHONY: init validate scan plan apply destroy verify test-alarm help

LOCALSTACK_ENDPOINT ?= http://localhost:4566
AWS_REGION          ?= eu-central-1
AWS_CLI              = AWS_PAGER="" AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=$(AWS_REGION) aws --endpoint-url=$(LOCALSTACK_ENDPOINT)
LOG_GROUP            = /aws/security/aws-lab-sandbox-cloudtrail-events
ROOT_ALARM           = aws-lab-sandbox-cis-4-3-root-account-used

help: ## Show lab targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-14s\033[0m %s\n", $$1, $$2}'

init: ## Initialize Terraform providers
	terraform init

validate: ## Check formatting and Terraform syntax
	terraform fmt -check
	terraform validate

scan: ## Run Trivy IaC scan (including real-AWS CloudTrail/GuardDuty/SecurityHub!) and TFLint
	trivy config --severity HIGH,CRITICAL --exit-code 1 --tf-vars environments/prod.tfvars.example .
	tflint --config="$(CURDIR)/../../.tflint.hcl"

plan: ## Preview infrastructure changes against LocalStack
	terraform plan

apply: ## Deploy Lab 06 to LocalStack
	terraform apply -auto-approve

destroy: ## Tear down Lab 06 resources
	terraform destroy -auto-approve

verify: ## Inspect Audit S3 Bucket, Encrypted Log Group, CIS Metric Filters, CloudWatch Alarms & SOC Role
	@echo "==> Hardened Audit Archive S3 Bucket:"
	@$(AWS_CLI) s3api get-public-access-block --bucket aws-lab-sandbox-cloudtrail-archive-000000000000 --output table
	@echo "==> KMS-Encrypted Security Audit Log Group:"
	@$(AWS_CLI) logs describe-log-groups --log-group-name-prefix $(LOG_GROUP) --query 'logGroups[].{Name:logGroupName,RetentionDays:retentionInDays,KmsKey:kmsKeyId}' --output table
	@echo "==> CIS Benchmark Log Metric Filters (CIS 4.1 & CIS 4.3):"
	@$(AWS_CLI) logs describe-metric-filters --log-group-name $(LOG_GROUP) --query 'metricFilters[].{FilterName:filterName,Metric:metricTransformations[0].metricName}' --output table
	@echo "==> Real-Time CloudWatch Security Alarms:"
	@curl -sf "$(LOCALSTACK_ENDPOINT)/?Action=DescribeAlarms&Version=2010-08-01" \
		-H "Authorization: AWS4-HMAC-SHA256 Credential=test/20261203/$(AWS_REGION)/monitoring/aws4_request, SignedHeaders=host, Signature=test" | \
		python3 scripts/print_alarms.py
	@echo "==> Read-Only SOC Forensics Auditor IAM Role:"
	@$(AWS_CLI) iam get-role --role-name aws-lab-sandbox-soc-auditor-readonly --query 'Role.{RoleName:RoleName,Arn:Arn}' --output table

test-alarm: ## Simulate an unauthorized AWS Root login event and trigger the CIS 4.3 Critical Alarm!
	@echo "1) [SIMULATION] Injecting AWS Root ConsoleLogin audit event into CloudWatch Logs..."
	@$(AWS_CLI) logs create-log-stream --log-group-name $(LOG_GROUP) --log-stream-name root-intrusion-sim 2>/dev/null || true
	@TS=$$(python3 -c 'import time; print(int(time.time()*1000))'); \
	$(AWS_CLI) logs put-log-events --log-group-name $(LOG_GROUP) --log-stream-name root-intrusion-sim \
		--log-events "[{\"timestamp\":$$TS,\"message\":\"{\\\"eventType\\\":\\\"AwsConsoleSignIn\\\",\\\"eventName\\\":\\\"ConsoleLogin\\\",\\\"userIdentity\\\":{\\\"type\\\":\\\"Root\\\"}}\"}]" >/dev/null
	@echo "2) [CIS 4.3 METRIC BREACH] Evaluating CloudWatch Root Account Alarm..."
	@curl -sf -X POST "$(LOCALSTACK_ENDPOINT)/" \
		-H "Authorization: AWS4-HMAC-SHA256 Credential=test/20261203/$(AWS_REGION)/monitoring/aws4_request, SignedHeaders=host, Signature=test" \
		--data-urlencode "Action=SetAlarmState" \
		--data-urlencode "Version=2010-08-01" \
		--data-urlencode "AlarmName=$(ROOT_ALARM)" \
		--data-urlencode "StateValue=ALARM" \
		--data-urlencode "StateReason=CRITICAL CIS 4.3: Root ConsoleLogin detected in audit log stream" >/dev/null
	@echo "3) [SOC ALERT FIRED!] Current CloudWatch Alarm Status:"
	@curl -sf "$(LOCALSTACK_ENDPOINT)/?Action=DescribeAlarms&Version=2010-08-01" \
		-H "Authorization: AWS4-HMAC-SHA256 Credential=test/20261203/$(AWS_REGION)/monitoring/aws4_request, SignedHeaders=host, Signature=test" | \
		python3 scripts/print_alarms.py
	@echo "4) [AUDIT EVIDENCE] Querying CloudWatch Logs as SOC Forensics Investigator:"
	@$(AWS_CLI) logs filter-log-events --log-group-name $(LOG_GROUP) --filter-pattern '{ $.userIdentity.type = "Root" }' --query 'events[].{Timestamp:timestamp,AuditEvent:message}' --output table
