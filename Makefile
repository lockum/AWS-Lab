SHELL := /bin/bash
.PHONY: up down health logs docs scan-all fmt-all help

LOCALSTACK_ENDPOINT ?= http://localhost:4566
DOCS_PORT           ?= 3000

help: ## Show available root commands
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-18s\033[0m %s\n", $$1, $$2}'

docs: ## Serve the AWS-Lab Documentation & Code Web UI at http://localhost:3000
	DOCS_PORT=$(DOCS_PORT) python3 scripts/docs_server.py --open

up: ## Start LocalStack in Docker (zero-cost local AWS)
	docker compose up -d
	@echo "Waiting for LocalStack health endpoint..."
	@for i in $$(seq 1 30); do \
		if curl -sf $(LOCALSTACK_ENDPOINT)/_localstack/health >/dev/null 2>&1; then \
			echo "LocalStack is ready at $(LOCALSTACK_ENDPOINT)"; \
			exit 0; \
		fi; \
		sleep 2; \
	done; \
	echo "Timed out waiting for LocalStack"; exit 1

down: ## Stop and clean up LocalStack containers
	docker compose down -v

health: ## Check LocalStack running services
	curl -s $(LOCALSTACK_ENDPOINT)/_localstack/health | python3 -m json.tool

logs: ## Follow LocalStack container logs
	docker compose logs -f localstack

fmt-all: ## Format all Terraform files across the repository
	terraform fmt -recursive labs/

scan-all: ## Run Trivy IaC security scan and TFLint across all labs
	@echo "==> Running Trivy config scan (failing on HIGH,CRITICAL)..."
	trivy config --severity HIGH,CRITICAL --exit-code 1 labs/
	@echo "==> Running TFLint..."
	tflint --chdir=labs --recursive --config="$(PWD)/.tflint.hcl"
