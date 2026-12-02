# Lab 01: Production 3-AZ High-Availability VPC & Keyless IAM Foundations

> **New to these AWS terms?** Read the **[Project 01 Study Guide ("What Is What")](../../docs/projects/01-foundations-vpc-iam.md)** first for plain-English explanations of VPC, Subnets, VPC Endpoints, Security Groups vs. NACLs, STS, and Permission Boundaries.

This lab builds a **production-ready, 3-AZ High-Availability (HA)** network and identity foundation — **100% zero-cost** in LocalStack:
- **3 Availability Zones** (`a`, `b`, `c`) — survives an entire AWS data center outage while preserving quorum (critical for EKS/etcd and Multi-AZ RDS).
- **2 Isolated Private Tiers** — **Private App/Compute Tier** (EKS nodes, APIs) + **Isolated Data Tier** (RDS/ElastiCache) with **Security Group Chaining** + **Stateless Data NACL** defense-in-depth.
- **Per-AZ Route Tables** — isolates AZ failure domains and avoids cross-AZ traffic costs.
- **FREE Gateway VPC Endpoints (S3 & DynamoDB)** — keeps AWS API traffic on the private AWS backbone with anti-exfiltration policies (`$0/hr`, no NAT Gateway).
- **KMS CMK (Auto-Rotation)** + **Encrypted VPC Flow Logs** + **Locked-Down Default SG (CIS 5.4)**.
- **Keyless IAM Role + Permission Boundary** — zero static keys, region-locked, anti-privilege-escalation.
- **Production Repo Patterns** — [`environments/`](./environments/) `.tfvars.example` files and [`backend.tf.example`](./backend.tf.example) (encrypted remote S3 state with native lockfile).

---

## Production 3-AZ HA Architecture

```mermaid
flowchart TB
  subgraph VPC["3-AZ Production HA VPC (10.20.0.0/16) — No IGW, No NAT GW"]
    subgraph AppTier["Tier 1: Private App / Compute (Per-AZ Route Tables)"]
      AppA["eu-central-1a<br/>10.20.11.0/24"]
      AppB["eu-central-1b<br/>10.20.12.0/24"]
      AppC["eu-central-1c<br/>10.20.13.0/24"]
    end

    subgraph DataTier["Tier 2: Isolated Data Tier (SG-Chained + Stateless NACL)"]
      DataA["eu-central-1a<br/>10.20.21.0/24"]
      DataB["eu-central-1b<br/>10.20.22.0/24"]
      DataC["eu-central-1c<br/>10.20.23.0/24"]
    end

    subgraph Endpoints["FREE Gateway VPC Endpoints (Anti-Exfiltration Policies)"]
      VPCE_S3["S3 Gateway Endpoint"]
      VPCE_DDB["DynamoDB Gateway Endpoint"]
    end

    AppTier -- "TCP 5432 ONLY<br/>(SG Chaining + NACL)" --> DataTier
    AppTier -- "HTTPS 443<br/>(Private Backbone)" --> Endpoints
    DataTier -. "Private Backbone" .-> Endpoints
  end

  subgraph Sec["Security, Encryption & Audit"]
    KMS["KMS CMK<br/>(Auto-Rotation Enabled)"]
    CW["CloudWatch Log Group<br/>(VPC Flow Logs)"]
    Role["Workload IAM Role<br/>(STS AssumeRole Only)"]
    PB["IAM Permission Boundary<br/>(Region Lock + Anti-Escalation)"]
    VPC -- "ALL traffic logs" --> CW
    KMS -.encrypts.-> CW
    PB -.caps max perms.-> Role
  end
```

---

## On-Prem / Kubernetes / GCP / Azure Mapping

| AWS Resource in This Lab | On-Prem / K8s Equivalent | GCP Equivalent | Azure Equivalent |
|---|---|---|---|
| 3-AZ Multi-Tier VPC (`app` + `data`) | Multi-rack VLANs + Tiered Network Zones | GCP VPC + Regional Private Subnets | Azure VNet + App/Data Subnets |
| Per-AZ Route Tables | Per-rack L3 routing isolation | Custom Static Routes | User Defined Routes (UDR) |
| S3 & DynamoDB Gateway Endpoints | Internal Storage/DB Proxy | Private Google Access | VNet Service Endpoints |
| SG Chaining (`app-sg -> data-sg`) | Calico/Cilium Pod-label `NetworkPolicy` | Tag-based VPC Firewall Rules | ASG-to-ASG NSG Rules |
| Data-Tier Network ACL (NACL) | Top-of-Rack stateless ACL | Hierarchical Firewall Policy | Subnet-level Firewall/ACL |
| `aws_flow_log` + KMS CMK | Cilium Hubble / NetFlow + Vault KMS | VPC Flow Logs + Cloud KMS (CMEK) | NSG Flow Logs + Key Vault CMK |
| IAM Permission Boundary + STS Role | Kyverno ceiling + Vault STS | Org Policy + SA Impersonation | Azure Policy + Managed Identity |

---

## How to Run (100% Free via LocalStack)

```bash
# 1. Make sure LocalStack is running (from repo root: make up)
cd labs/01-foundations-vpc-iam

# 2. Validate, Scan (Trivy + TFLint), Apply & Verify
make init
make validate
make scan
make apply
make verify
```

### Test Keyless STS `AssumeRole`
```bash
AWS_PAGER="" AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=eu-central-1 \
  aws --endpoint-url=http://localhost:4566 sts assume-role \
  --role-arn arn:aws:iam::000000000000:role/aws-lab-sandbox-private-workload-role \
  --role-session-name lab-01-test
```

### Tear Down
```bash
make destroy
```

---

## Interview Talking Points (Senior Platform / DevSecOps)
- **Why 3 AZs instead of 2?** Distributed consensus systems (Kubernetes/etcd, Kafka, CockroachDB, Multi-AZ databases) require an odd number of failure domains ($2f + 1 = 3$) to maintain quorum if an entire Availability Zone goes offline.
- **Why Per-AZ Route Tables?** If you later attach per-AZ NAT Gateways or Transit Gateways, per-AZ route tables keep traffic inside its local AZ — avoiding both cross-AZ failure cascades and AWS cross-AZ data transfer fees ($0.01/GB each way).
- **What is Security Group Chaining?** Instead of hardcoding IP CIDRs on your database Security Group, `private_data` SG allows port `5432` *only* from `referenced_security_group_id = private_app`. Even if app pods/EC2s autoscale to new IPs, access stays tightly locked to that tier.
- **Why pair a NACL with a Security Group on the Data Tier?** Defense-in-depth: Security Groups are stateful and attached to ENIs; NACLs are stateless and guard the entire subnet boundary. Even if someone misconfigures a DB Security Group, the Data NACL still blocks non-App-tier traffic.
