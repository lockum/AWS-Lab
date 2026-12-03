# AWS DevSecOps & Platform Engineering Lab (`AWS-Lab`)

A personal, **zero-cost** AWS playground, reference notebook, and Terraform IaC monorepo designed for engineers transitioning from **on-premises Kubernetes, GCP, and Azure DevOps** to production-grade **AWS**.

Every lab runs **100% free locally** against **LocalStack** (via Docker) and includes a clean `use_localstack` toggle so the exact same Terraform modules can optionally deploy to an **AWS Free Tier** account without hidden cost traps.

---

## Quick Start (Zero-Cost Local AWS)

### 1. Prerequisites
```bash
brew tap hashicorp/tap
brew install hashicorp/tap/terraform awscli trivy terraform-linters/tap/tflint
```
Ensure **Docker Desktop** (or Colima/OrbStack) is running.

### 2. Start LocalStack
```bash
make up        # Starts LocalStack at http://localhost:4566
make health    # Verifies active emulated AWS services
```

### 3. Run Your First Lab
```bash
cd labs/01-foundations-vpc-iam
make init
make scan      # Trivy IaC + TFLint security gates (must pass with 0 HIGH/CRITICAL)
make plan
make apply
```

### 4. Clean Up
```bash
make destroy   # Inside the lab folder
cd ../..
make down      # Stops LocalStack container
```

---

## Learning Roadmap & Labs

| # | Lab | Focus | On-Prem / GCP / Azure Equivalent | Status |
|---|---|---|---|---|
| 01 | [`01-foundations-vpc-iam`](./labs/01-foundations-vpc-iam/) | Zero-Trust VPC, Private Subnets, VPC Endpoints, IAM Roles & Permission Boundaries | Calico/Cilium NetworkPolicy, GCP VPC + Private Google Access, GCP IAM | Ready |
| 02 | [`02-kms-s3-secrets`](./labs/02-kms-s3-secrets/) | KMS CMKs with auto-rotation, hardened S3, Secrets Manager & SSM | HashiCorp Vault, GCP Cloud KMS + GCS + Secret Manager | Ready |
| 03 | [`03-keyless-cicd-oidc`](./labs/03-keyless-cicd-oidc/) | GitHub Actions OIDC Federation, Plan/Apply Role Separation & Encrypted TF State | GCP Workload Identity Federation, Azure Federated Credentials | Ready |
| 04 | `04-policy-as-code-remediation` | EventBridge + Lambda auto-remediation & AWS Config rules | Kyverno / OPA Gatekeeper, Azure Policy | Planned |
| 05 | `05-containers-ecr-eks-patterns` | Hardened ECR + EKS Pod Identity / IRSA patterns | Harbor + on-prem K8s, GCP Artifact Registry + GKE Workload Identity | Planned |
| 06 | `06-observability-cloudtrail` | KMS-encrypted CloudTrail, CloudWatch Logs, Security Hub patterns | Falco / Audit logs, GCP Cloud Audit Logs | Planned |

---

## Reference Notebook Docs

- **[Notebook Index (`docs/`)](./docs/README.md):** All guides organized by **Foundations** and **Project ("What Is What" Services & Terms)**.
- **[AWS Rosetta Stone](./docs/foundations/aws-rosetta-stone.md):** Side-by-side translation table from **On-Prem Kubernetes / GCP / Azure DevOps** to **AWS**.
- **[Free-Tier & LocalStack Guardrails](./docs/foundations/free-tier-guardrails.md):** What is free forever, what silently bills you (NAT Gateways, WAF, etc.), and how to switch between LocalStack and real AWS safely.
- **[Project 01 Study Guide](./docs/projects/01-foundations-vpc-iam.md):** Plain-English breakdown of VPC, Subnets, VPC Endpoints, Security Groups vs. NACLs, IAM Roles, STS, and Permission Boundaries.

---

## Architectural Guardrails (Enforced in Every Lab)
1. **Zero Static Credentials:** Never commit or generate `aws_access_key_id` / `aws_secret_access_key`. Use GitHub Actions OIDC (`id-token: write`) + STS `AssumeRole`.
2. **Zero-Trust Networking:** Isolated private subnets by default, strict Security Groups, and VPC Endpoints (PrivateLink) instead of NAT Gateways.
3. **Encryption Everywhere:** Customer Managed Keys (KMS CMK) with automatic key rotation enabled for stateful resources.
4. **Shift-Left Security Gates:** Every PR runs `terraform fmt -check`, `terraform validate`, `tflint`, and `trivy config --severity HIGH,CRITICAL` via [`.github/workflows/terraform-security.yml`](./.github/workflows/terraform-security.yml).
