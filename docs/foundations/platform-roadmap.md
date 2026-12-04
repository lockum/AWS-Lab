# Enterprise AWS DevSecOps Platform Schema & Learning Roadmap

This document shows **how all 6 labs connect into one cohesive, production-grade AWS Landing Zone** — moving step-by-step from zero to a Senior AWS Platform & DevSecOps Architect.

---

## 1. Master Platform Architecture Schema

```mermaid
flowchart TB
  subgraph CICD["Layer 3: Keyless CI/CD & Shift-Left Gates (Lab 03)"]
    GHA["GitHub Actions<br/>(fmt, validate, TFLint, Trivy)"]
    OIDC["IAM OIDC Provider<br/>(Zero Static Keys)"]
    Roles["Plan Role (Read-Only PRs)<br/>Apply Role (Protected main)"]
    State["Encrypted TF Remote State S3<br/>(Native .tflock)"]
    GHA -- "Signed JWT" --> OIDC --> Roles --> State
  end

  subgraph Net["Layer 1: 3-AZ High-Availability Network & Identity Ceiling (Lab 01)"]
    VPC["Zero-Trust VPC (10.20.0.0/16)<br/>3 AZs (1a, 1b, 1c) — No NAT GW"]
    AppSub["Private App Subnets (x3)<br/>Per-AZ Route Tables"]
    DataSub["Isolated Data Subnets (x3)<br/>SG-Chained + Stateless NACL"]
    VPCE["FREE Gateway Endpoints<br/>(S3 & DynamoDB Private Backbone)"]
    PB["IAM Permission Boundaries<br/>(Region Lock + Anti-Escalation)"]
    VPC --> AppSub --> DataSub
    AppSub --> VPCE
  end

  subgraph Data["Layer 2: Encryption, Hardened Storage & Secrets Vault (Lab 02)"]
    KMS["Separated KMS CMKs<br/>(Storage Key + Secrets Key, Auto-Rotated)"]
    S3["5-Point Hardened S3<br/>(Public Blocked, SSE-KMS, Bucket Key, TLS)"]
    Vault["Secrets Manager &<br/>SSM Parameter Store (Free)"]
    KMS -.encrypts.-> S3
    KMS -.encrypts.-> Vault
  end

  subgraph Gov["Layer 4: Shift-Right Policy-as-Code & Auto-Remediation (Lab 04)"]
    EB["Amazon EventBridge<br/>(Real-Time Drift Watch)"]
    Lambda["Python 3.12 Remediator Lambda<br/>(X-Ray Active + SQS DLQ)"]
    SNS["Encrypted SNS Security Alerts"]
    EB -- "Detects Tampering" --> Lambda
    Lambda -- "Auto-Fixes Guardrails" --> S3
    Lambda -- "Publishes Incident" --> SNS
  end

  subgraph K8s["Layer 5: Containers & Kubernetes Security (Lab 05 — Next)"]
    ECR["Hardened Amazon ECR<br/>(Immutable Tags + Scan on Push)"]
    EKS["Amazon EKS Patterns<br/>(EKS Pod Identity / IRSA)"]
    ECR --> EKS
  end

  subgraph Obs["Layer 6: Account Audit & Threat Detection (Lab 06 — Planned)"]
    CT["Multi-Region CloudTrail<br/>(SHA-256 Log Validation)"]
    CW["KMS-Encrypted CloudWatch<br/>Logs & Alarms"]
    GD["GuardDuty & Security Hub<br/>(CIS Benchmark Posture)"]
    CT --> CW --> GD
  end

  Roles ==>|"Deploys Safely"| Net
  Roles ==>|"Deploys Safely"| Data
  EKS -.->|"Runs Inside"| AppSub
  Data -.->|"Feeds Secrets To"| EKS
  Gov -.->|"Enforces Compliance Across"| Data
  Obs -.->|"Audits Every API Call"| Net
```

---

## 2. Step-by-Step Progression Roadmap

```mermaid
flowchart LR
  L1["01: VPC & IAM<br/>(Done)"] --> L2["02: KMS, S3 & Secrets<br/>(Done)"]
  L2 --> L3["03: Keyless OIDC CI/CD<br/>(Done)"]
  L3 --> L4["04: Auto-Remediation<br/>(Done)"]
  L4 --> L5["05: ECR & EKS Patterns<br/>(Done)"]
  L5 --> L6["06: CloudTrail & SIEM<br/>(Done)"]
  L6 --> L7["07: Networking Deep-Dive<br/>(Done)"]
```

| Stage | Lab | Real-World Question Answered | Status |
|---|---|---|---|
| **1. Network & Identity** | [`01-foundations-vpc-iam`](../../labs/01-foundations-vpc-iam/) | *"Where do workloads live safely across 3 data centers without public IPs, paid NAT Gateways, or static keys?"* | **Completed** |
| **2. Crypto & Vault** | [`02-kms-s3-secrets`](../../labs/02-kms-s3-secrets/) | *"How do we encrypt files with our own rotating keys, lock down S3 100%, and store DB passwords/config safely?"* | **Completed** |
| **3. Keyless CI/CD** | [`03-keyless-cicd-oidc`](../../labs/03-keyless-cicd-oidc/) | *"How does GitHub Actions deploy Terraform into AWS with zero stored AWS keys while blocking untrusted PRs?"* | **Completed** |
| **4. Self-Healing Guardrails** | [`04-policy-as-code-remediation`](../../labs/04-policy-as-code-remediation/) | *"What happens if someone clicks in the AWS Console at 2 AM and breaks a security rule? How does AWS auto-fix it?"* | **Completed** |
| **5. Containers & K8s** | [`05-containers-ecr-eks-patterns`](../../labs/05-containers-ecr-eks-patterns/) | *"How do we harden container registries (ECR) and give Kubernetes pods AWS permissions without static keys?"* | **Completed** |
| **6. Audit & Threat Detection** | [`06-observability-cloudtrail`](../../labs/06-observability-cloudtrail/) | *"How do we record an immutable audit trail of every AWS API call and detect attacks automatically?"* | **Completed** |
| **7. Enterprise Networking** | [`07-aws-networking-deep-dive`](../../labs/07-aws-networking-deep-dive/) | *"How do ALB/NLB, Route 53 Private DNS, Multi-VPC Peering/Transit Gateway, and On-Premises VPN/Direct Connect all fit together?"* | **Completed** |
| **8. Compute & HA Databases** | [`08-ec2-imdsv2-ssm-rds-patterns`](../../labs/08-ec2-imdsv2-ssm-rds-patterns/) | *"How do we manage EC2 without SSH/Bastions (`IMDSv2` + SSM) and run Multi-AZ RDS without static passwords?"* | **Completed** |
| **9. Serverless Stack** | [`09-serverless-apigw-lambda-dynamodb`](../../labs/09-serverless-apigw-lambda-dynamodb/) | *"How do we build scale-to-zero APIs with API Gateway, Lambda, and KMS DynamoDB (`PITR`)?"* | **Completed** |
| **10. Org Governance & DRY IaC** | [`10-orgs-scps-and-reusable-modules`](../../labs/10-orgs-scps-and-reusable-modules/) | *"How do we govern 50+ AWS accounts with SCPs and enforce defaults via reusable Terraform `modules/`?"* | **Completed** |
| **11. Visual K8s GitOps** | [`11-eks-gitops-argocd-eso`](../../labs/11-eks-gitops-argocd-eso/) | *"How does `GitHub -> Argo CD -> Kubernetes` pull secrets from AWS Secrets Manager and wire up ALB/Route 53?"* | **Completed** |
