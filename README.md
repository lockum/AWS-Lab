# AWS DevSecOps & Platform Engineering Lab (`AWS-Lab`)

A personal, **zero-cost** AWS playground, reference notebook, and production-grade Terraform IaC monorepo designed for engineers transitioning from **on-premises Kubernetes, GCP, and Azure DevOps** to **Enterprise AWS**.

Every lab runs **100% free locally** against **LocalStack** (via Docker), passes automated **Trivy + TFLint** CI security gates on GitHub Actions, and includes a clean `use_localstack` toggle for real AWS Free Tier compatibility.

---

## Enterprise Platform Schema & Roadmap

> Full architectural breakdown: **[Master Platform Schema & 6-Lab Roadmap](./docs/foundations/platform-roadmap.md)**

```mermaid
flowchart TB
  subgraph CICD["Lab 03: Keyless GitHub Actions OIDC & Remote State"]
    GHA["GitHub Actions<br/>(fmt + validate + TFLint + Trivy)"] --> OIDC["IAM OIDC Provider +<br/>Plan / Apply Role Split"] --> TFState["KMS-Encrypted S3 State<br/>(Native .tflock)"]
  end

  subgraph Foundation["Lab 01: 3-AZ High-Availability Network & Identity Ceiling"]
    VPC["3-AZ Zero-Trust VPC<br/>(App Tier + Isolated Data Tier)"] --> VPCE["FREE Gateway Endpoints<br/>(S3 & DynamoDB)"]
    VPC --> SG["SG Chaining + Data NACL +<br/>IAM Permission Boundaries"]
  end

  subgraph DataSec["Lab 02: Encryption, Hardened S3 & Secrets Vault"]
    KMS["Separated KMS CMKs<br/>(Storage + Secrets, Auto-Rotation)"] --> S3["5-Point Hardened S3<br/>(SSE-KMS + Bucket Key + TLS)"]
    KMS --> Sec["Secrets Manager &<br/>SSM Parameter Store"]
  end

  subgraph Gov["Lab 04: Real-Time Policy-as-Code Auto-Remediation"]
    EB["EventBridge Drift Rule"] --> Lambda["Python 3.12 Lambda<br/>(X-Ray + SQS DLQ)"] --> Alert["Auto-Fix S3 +<br/>Encrypted SNS Alert"]
  end

  subgraph Next["Labs 05 & 06: Cloud-Native Workloads & SIEM (Upcoming)"]
    K8s["Lab 05: Hardened ECR +<br/>EKS Pod Identity"] --> Audit["Lab 06: Multi-Region CloudTrail +<br/>GuardDuty / Security Hub"]
  end

  CICD ==>|"Provisions"| Foundation
  CICD ==>|"Provisions"| DataSec
  Gov -.->|"Self-Heals Drift"| DataSec
  Foundation -.->|"Hosts"| Next
```

| # | Lab | Focus | On-Prem / GCP / Azure Equivalent | Status |
|---|---|---|---|---|
| 01 | [`01-foundations-vpc-iam`](./labs/01-foundations-vpc-iam/) | 3-AZ HA Zero-Trust VPC, App/Data Tiers, S3/DynamoDB Endpoints, SG Chaining, NACLs & Permission Boundaries | VLANs + Calico/Cilium NetworkPolicy, GCP VPC + Private Google Access | **Ready** |
| 02 | [`02-kms-s3-secrets`](./labs/02-kms-s3-secrets/) | Separated KMS CMKs (auto-rotation), 5-point hardened S3, Secrets Manager & SSM Parameter Store | HashiCorp Vault, GCP Cloud KMS + GCS + Secret Manager | **Ready** |
| 03 | [`03-keyless-cicd-oidc`](./labs/03-keyless-cicd-oidc/) | GitHub Actions OIDC Federation, Plan/Apply Role Separation & Encrypted S3 Remote State | GCP Workload Identity Federation, Azure Federated Credentials | **Ready** |
| 04 | [`04-policy-as-code-remediation`](./labs/04-policy-as-code-remediation/) | EventBridge + Python 3.12 Lambda auto-remediation, encrypted SNS alerts & SQS DLQ | Kyverno Mutate/Enforce Policies, Azure Policy | **Ready** |
| 05 | [`05-containers-ecr-eks-patterns`](./labs/05-containers-ecr-eks-patterns/) | Hardened ECR (immutable + KMS), EKS Pod Identity vs. IRSA & CIS EKS Blueprint | Harbor + on-prem K8s, GCP Artifact Registry + GKE Workload Identity | **Ready** |
| 06 | [`06-observability-cloudtrail`](./labs/06-observability-cloudtrail/) | Hardened Audit S3, CIS 4.1/4.3 CloudWatch Alarms, SOC Role & Multi-Region CloudTrail/SIEM | K8s Audit + Falco + Loki, GCP Cloud Audit Logs | **Ready** |
| 07 | [`07-aws-networking-deep-dive`](./labs/07-aws-networking-deep-dive/) | End-to-End AWS Networking: Public/Private/Data Tiers, ALB/NLB, Route 53 Private DNS, Multi-VPC Peering/TGW & On-Prem VPN | VLANs/VRFs, BGP, HAProxy/F5, Bind DNS, IPSec/MPLS | **Ready** |
| 08 | [`08-ec2-imdsv2-ssm-rds-patterns`](./labs/08-ec2-imdsv2-ssm-rds-patterns/) | Zero-SSH EC2 (`IMDSv2` + SSM Session Manager) & Multi-AZ RDS PostgreSQL (Passwordless IAM Auth) | Hardened Linux VMs + Patroni/Cloud SQL HA | **Ready** |
| 09 | [`09-serverless-apigw-lambda-dynamodb`](./labs/09-serverless-apigw-lambda-dynamodb/) | Scale-to-Zero Serverless API: API Gateway + Python 3.12 Lambda + KMS DynamoDB (`PITR`) | Kong/Envoy + Serverless + Cassandra/Firestore | **Ready** |
| 10 | [`10-orgs-scps-and-reusable-modules`](./labs/10-orgs-scps-and-reusable-modules/) | Multi-Account AWS Organizations, Service Control Policies (SCPs) & Reusable [`modules/hardened-s3`](./modules/hardened-s3/) | GCP Folders/Org Policies, Azure Mgmt Groups | **Ready** |
| 11 | [`11-eks-gitops-argocd-eso`](./labs/11-eks-gitops-argocd-eso/) | **Visual GitOps Lab:** `GitHub -> Argo CD UI -> K8s + External Secrets Operator -> LocalStack AWS` | `GitLab -> Argo CD -> On-Prem K8s + Vault` | **Ready** |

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

### 3. Run Any Lab
```bash
cd labs/04-policy-as-code-remediation
make init
make validate
make scan      # Trivy IaC + TFLint security gates (must pass with 0 HIGH/CRITICAL)
make apply
make verify
make test-drift # (Lab 04) Live attack & auto-remediation simulation!
```

---

## Reference Notebook Docs (`docs/`) — Browse as a Local Website!

Launch the built-in **AWS-Lab Documentation & Code Web UI** on `http://localhost:3000` (renders Mermaid diagrams, syntax-highlighted `.tf`/`.yaml` lab files, dark/light theme, and instant `/` search — zero install required):

```bash
make docs
```

- **[Notebook Index](./docs/README.md):** All 11 project guides organized by **Foundations** and **Project ("What Is What" Services & Terms)**.
- **[AWS Architecture & Troubleshooting Handbook](./docs/foundations/aws-troubleshooting-and-architecture-guide.md):** The **7-Layer `AccessDenied` Debugging Checklist** & network timeout troubleshooting guide.
- **[Master Platform Schema & Roadmap](./docs/foundations/platform-roadmap.md):** Visual architecture of how all layers connect.
- **[AWS Rosetta Stone](./docs/foundations/aws-rosetta-stone.md):** Side-by-side translation table from **On-Prem Kubernetes / GCP / Azure DevOps** to **AWS**.
- **[Free-Tier & LocalStack Guardrails](./docs/foundations/free-tier-guardrails.md):** Cost traps to avoid (NAT Gateways, WAF, etc.) and LocalStack tips.

---

## Architectural Guardrails (Enforced in Every Lab)
1. **Zero Static Credentials:** Never commit or generate `aws_access_key_id` / `aws_secret_access_key`. Use GitHub Actions OIDC (`id-token: write`) + STS `AssumeRole`.
2. **Zero-Trust 3-AZ Networking:** Isolated private subnets by default, strict Security Group Chaining, stateless NACLs, and free Gateway VPC Endpoints instead of NAT Gateways.
3. **Encryption Everywhere:** Dedicated Customer Managed Keys (KMS CMK) with automatic key rotation enabled for stateful resources.
4. **Shift-Left + Shift-Right Security:** Every PR runs `terraform fmt -check`, `terraform validate`, `tflint`, and `trivy config --severity HIGH,CRITICAL` via [`.github/workflows/terraform-security.yml`](./.github/workflows/terraform-security.yml), backed by EventBridge + Lambda runtime drift auto-remediation.
