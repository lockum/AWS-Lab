SHELL := /bin/bash
.PHONY: init validate scan plan apply destroy cluster-up gitops-sync local-preview argocd-password open-argocd open-app verify cluster-down help

CLUSTER_NAME        ?= aws-lab-gitops
LOCALSTACK_ENDPOINT ?= http://localhost:4566
AWS_REGION          ?= eu-central-1
AWS_CLI              = AWS_PAGER="" AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=$(AWS_REGION) aws --endpoint-url=$(LOCALSTACK_ENDPOINT)

help: ## Show all Lab 11 targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-18s\033[0m %s\n", $$1, $$2}'

init: ## Initialize Terraform providers
	terraform init

validate: ## Check formatting and Terraform syntax
	terraform fmt -check
	terraform validate

scan: ## Run Trivy IaC scan (Terraform + GitOps Kubernetes YAMLs!) and TFLint
	trivy config --severity HIGH,CRITICAL --exit-code 1 .
	tflint --config="$(CURDIR)/../../.tflint.hcl"

apply: ## 1. Provision KMS CMK, Secrets Manager Secret & EKS Roles in LocalStack
	terraform apply -auto-approve

cluster-up: ## 2. Boot kind K8s cluster, install Argo CD + ESO, and bridge to LocalStack!
	@command -v kind >/dev/null 2>&1 || { echo "Install kind & helm first: brew install kind helm"; exit 1; }
	@command -v helm >/dev/null 2>&1 || { echo "Install helm first: brew install kind helm"; exit 1; }
	@if ! kind get clusters | grep -qx "$(CLUSTER_NAME)"; then \
		kind create cluster --name "$(CLUSTER_NAME)"; \
	fi
	@echo "==> Bridging LocalStack container into kind Docker network..."
	@docker network connect kind aws-lab-localstack 2>/dev/null || true
	@LS_IP=$$(docker inspect -f '{{.NetworkSettings.Networks.kind.IPAddress}}' aws-lab-localstack); \
	echo "LocalStack kind-bridge IP: $$LS_IP"; \
	kubectl create namespace platform --dry-run=client -o yaml | kubectl apply -f -; \
	kubectl -n platform create secret generic localstack-eso-creds \
		--from-literal=access-key=test --from-literal=secret-key=test \
		--dry-run=client -o yaml | kubectl apply -f -; \
	printf "apiVersion: v1\nkind: Service\nmetadata:\n  name: localstack-bridge\n  namespace: platform\nspec:\n  ports:\n    - port: 4566\n      targetPort: 4566\n---\napiVersion: v1\nkind: Endpoints\nmetadata:\n  name: localstack-bridge\n  namespace: platform\nsubsets:\n  - addresses:\n      - ip: %s\n    ports:\n      - port: 4566\n" "$$LS_IP" | kubectl apply -f -
	@echo "==> Installing External Secrets Operator (ESO) via Helm..."
	@helm repo add external-secrets https://charts.external-secrets.io >/dev/null
	@helm repo update >/dev/null
	@helm upgrade --install external-secrets external-secrets/external-secrets \
		-n external-secrets --create-namespace \
		--set 'extraEnv[0].name=AWS_ENDPOINT_URL' \
		--set 'extraEnv[0].value=http://localstack-bridge.platform.svc.cluster.local:4566' \
		--set 'extraEnv[1].name=AWS_SECRETSMANAGER_ENDPOINT' \
		--set 'extraEnv[1].value=http://localstack-bridge.platform.svc.cluster.local:4566' \
		--set 'extraEnv[2].name=AWS_STS_ENDPOINT' \
		--set 'extraEnv[2].value=http://localstack-bridge.platform.svc.cluster.local:4566' \
		--wait
	@echo "==> Installing Argo CD..."
	@kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
	@kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml >/dev/null
	@echo "==> Waiting for Argo CD Server to become Ready..."
	@kubectl rollout status deployment/argocd-server -n argocd --timeout=180s
	@echo "Cluster, ESO, LocalStack Bridge, and Argo CD are READY!"

gitops-sync: ## 3. Register Argo CD Application (pulls from github.com/lockum/AWS-Lab!)
	kubectl apply -f argocd/application.yaml
	@echo "==> Waiting for ESO to sync AWS Secret & Dashboard Pods to start..."
	@for i in $$(seq 1 30); do \
		if kubectl get deployment gitops-visual-dashboard -n platform >/dev/null 2>&1; then \
			kubectl rollout status deployment/gitops-visual-dashboard -n platform --timeout=120s && break; \
		fi; \
		sleep 3; \
	done

local-preview: ## Deploy gitops-app/ directly before pushing to GitHub (instant local test)
	kubectl apply -f gitops-app/
	kubectl rollout status deployment/gitops-visual-dashboard -n platform --timeout=120s

argocd-password: ## Print Argo CD admin login credentials for https://localhost:8080
	@echo "URL:      https://localhost:8080"
	@echo "Username: admin"
	@printf "Password: "; kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d; echo ""

open-argocd: ## Port-forward Argo CD Web UI at https://localhost:8080
	@echo "==> Open https://localhost:8080 in your browser (accept self-signed cert)"
	@$(MAKE) --no-print-directory argocd-password
	kubectl port-forward svc/argocd-server -n argocd 8080:443

open-app: ## Port-forward Live Deployed App Dashboard at http://localhost:8090
	@echo "==> Open http://localhost:8090 in your browser!"
	kubectl port-forward svc/gitops-visual-dashboard -n platform 8090:8080

verify: ## Inspect AWS Secret, ESO ExternalSecret sync status, Argo CD App & Running Pods
	@echo "==> 1. Secret Stored in LocalStack AWS Secrets Manager:"
	@$(AWS_CLI) secretsmanager get-secret-value --secret-id aws-lab-sandbox/gitops/app-runtime --query '{Name:Name,Value:SecretString}' --output table
	@echo "==> 2. External Secrets Operator Sync Status in Kubernetes:"
	@kubectl get secretstore,externalsecret,secret -n platform
	@echo "==> 3. Argo CD Application & Running Pods:"
	@kubectl get applications -n argocd 2>/dev/null || true
	@kubectl get pods,svc,ingress -n platform

cluster-down: ## Delete local kind Kubernetes cluster to free RAM
	kind delete cluster --name "$(CLUSTER_NAME)"

destroy: ## Tear down LocalStack Terraform resources & kind cluster
	-$(MAKE) cluster-down
	terraform destroy -auto-approve
