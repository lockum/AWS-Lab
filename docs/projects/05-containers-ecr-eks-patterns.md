# Project 05 Notebook: Containers, ECR & EKS Security Patterns

> **Lab Code:** [`labs/05-containers-ecr-eks-patterns`](../../labs/05-containers-ecr-eks-patterns/)

This guide translates your on-premises Kubernetes & GKE/AKS knowledge into AWS container services.

---

## Services & Terms Explained

### 1. Amazon ECR (Elastic Container Registry)
- **What it is:** AWS's private Docker/OCI container image registry.
- **On-Prem / GCP / Azure Equivalent:** Harbor / GCP Artifact Registry / Azure Container Registry (ACR).
- **Mandatory Hardening:**
  - `image_tag_mutability = "IMMUTABLE"` (prevents overwriting `:v1.2.3` or `:latest` silently).
  - `scan_on_push = true` (automatic vulnerability scanning).
  - KMS CMK encryption + Lifecycle Policy (auto-delete untagged images after 7 days).

### 2. Amazon EKS (Elastic Kubernetes Service)
- **What it is:** AWS's managed Kubernetes control plane.
- **Key Difference from GKE:** In EKS, **you** manage VPC CNI networking (`aws-vpc-cni` assigns real VPC private IPs directly to Pods!), node groups, and add-ons (CoreDNS, kube-proxy, EBS CSI driver).
- **Cost Note:** EKS Control Plane costs **$0.10/hr (~$73/mo)** in real AWS and is not in LocalStack Community — so we validate EKS Terraform with `trivy` + `tflint` and practice pod/GitOps workflows locally with `kind`/`k3d`.

### 3. EKS Pod Identity vs. IRSA (IAM Roles for Service Accounts)
- **The Problem:** How does a Kubernetes Pod access S3 or Secrets Manager without static AWS keys or inheriting the EC2 node's overly broad IAM role?
- **IRSA (Older Standard):** Uses a per-cluster IAM OIDC provider + annotation (`eks.amazonaws.com/role-arn`) on the Kubernetes `ServiceAccount`.
- **EKS Pod Identity (Modern AWS Standard):** Replaces per-cluster OIDC setup with a lightweight EKS add-on agent (`eks-pod-identity-agent`) and a clean `aws_eks_pod_identity_association` resource mapping `(Cluster, Namespace, ServiceAccount) -> IAM Role`.
- **GCP / On-Prem Equivalent:** GKE Workload Identity / Vault Kubernetes Auth Method.
