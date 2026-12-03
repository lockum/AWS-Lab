# Project 10 Notebook: Multi-Account AWS Organizations, SCPs & Reusable Modules

> **Lab Code:** [`labs/10-orgs-scps-and-reusable-modules`](../../labs/10-orgs-scps-and-reusable-modules/) & [`modules/hardened-s3`](../../modules/hardened-s3/)

This notebook covers **how enterprise platform teams govern 10–500 AWS accounts** and package security defaults into **reusable Terraform Golden Modules**.

---

## 1. Why Never Run Everything in One AWS Account?

In Kubernetes on-prem, you isolate teams using Namespaces or separate clusters; in GCP you use **Folders & Projects**; in Azure you use **Management Groups & Subscriptions**.
In **AWS**, the hard blast-radius and billing boundary is an **AWS Account**, organized under **AWS Organizations**:

```mermaid
flowchart TB
  Root["AWS Organization Root"]
  SecOU["Security OU"]
  WorkOU["Workloads OU"]
  SandOU["Sandbox OU"]

  LogAcct["Log Archive Account<br/>(Immutable CloudTrail S3)"]
  SecAcct["Security Tooling Account<br/>(GuardDuty / SOC)"]
  ProdAcct["Production Account"]
  DevAcct["Staging / Dev Account"]
  PlayAcct["Developer Sandbox Account"]

  Root --> SecOU --> LogAcct & SecAcct
  Root --> WorkOU --> ProdAcct & DevAcct
  Root --> SandOU --> PlayAcct
```

---

## 2. Service Control Policies (SCPs) vs. Permission Boundaries vs. IAM Policies

| Guardrail | Attached To | Who Does It Restrict? | Grants Permissions? |
|---|---|---|---|
| **SCP (Service Control Policy)** | **Organization Root, OU, or AWS Account** | **EVERYONE** in that member account — **including `AdministratorAccess` and the Account `Root` user!** *(Does not apply to the Management Account itself.)* | **No** (Ceiling only) |
| **IAM Permission Boundary** | Specific **IAM Role** or User | Only that individual Role/User | **No** (Ceiling only) |
| **IAM Identity Policy** | IAM Role, Group, or User | Grants actual `Allow` permissions | **Yes** |

### Critical Real-World SCP Gotcha: Global Services!
If you write a **Region-Lock SCP** (`Deny *` when `aws:RequestedRegion != "eu-central-1"`), you **MUST** use `NotAction` to exempt global AWS services (`iam:*`, `sts:*`, `organizations:*`, `route53:*`, `cloudfront:*`, `support:*`) because global services always execute against `us-east-1` control planes under the hood! Forgetting `NotAction` locks out IAM across your entire account.

---

## 3. Platform Engineering DRY Pattern: Terraform "Golden Modules" (`modules/`)

In Labs 02–06, we wrote ~100 lines of S3 hardening resources so you could see every single resource block explicitly.
In a real platform engineering team:
1. Platform Engineering publishes a versioned **Golden Module** (`modules/hardened-s3`) where `BlockPublicAccess`, `SSE-KMS + Bucket Key`, `Versioning`, `TLS-Only Policy`, `Server Access Logging`, and `Lifecycle` are **baked in and impossible to forget**.
2. Application teams instantiate a compliant bucket in **8 lines of code** (`module "artifacts" { source = "../../modules/hardened-s3" ... }`).
