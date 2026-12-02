# Project 01 Notebook: VPC, Private Networking & IAM Foundations

> **Lab Code:** [`labs/01-foundations-vpc-iam`](../../labs/01-foundations-vpc-iam/)

This guide explains every AWS service and term used in **Project 01** — what it is, why it exists, and how it maps to On-Prem / GCP / Azure.

---

## Networking Terms & Services

### 1. Region & Availability Zone (AZ)
- **What it is:** A **Region** (e.g., `eu-central-1` Frankfurt) is a geographic area. Inside each region are 3+ isolated physical data centers called **Availability Zones** (`eu-central-1a`, `eu-central-1b`, `eu-central-1c`).
- **GCP / Azure Equivalent:** GCP Region & Zone / Azure Region & Availability Zone.
- **Why it matters:** In AWS, **VPCs are Regional** (unlike GCP where VPCs are global), and **Subnets belong to a single AZ**. Always deploy across at least 2 AZs for high availability.

### 2. Amazon VPC (Virtual Private Cloud)
- **What it is:** Your own logically isolated private virtual network in AWS with a CIDR block (e.g., `10.20.0.0/16`).
- **On-Prem / GCP / Azure Equivalent:** Dedicated VLAN/VRF / GCP VPC / Azure VNet.
- **Key settings we enable:** `enable_dns_support = true` and `enable_dns_hostnames = true` (required for private VPC Endpoints and internal DNS resolution).

### 3. Private Subnet vs. Public Subnet
- **What it is:** A **Subnet** is a smaller IP range carved out of a VPC (e.g., `10.20.1.0/24`) inside one AZ.
  - A **Public Subnet** has a route to an **Internet Gateway (IGW)** (`0.0.0.0/0 -> igw-...`).
  - A **Private Subnet** has **no route to an IGW** and sets `map_public_ip_on_launch = false`.
- **Zero-Trust Rule:** Workloads, databases, and Kubernetes worker nodes should always live in **Private Subnets**.

### 4. Route Table
- **What it is:** A set of routing rules attached to one or more subnets that decides where network packets go.
- **In Project 01:** Our private route table has **no `0.0.0.0/0` internet route**. Traffic can only stay inside the VPC (`10.20.0.0/16`) or flow privately through our **S3 Gateway VPC Endpoint**.

### 5. Internet Gateway (IGW) vs. NAT Gateway vs. VPC Endpoint
- **Internet Gateway (IGW):** Connects public subnets to the public internet (bi-directional). Free, but exposes resources publicly if misconfigured.
- **NAT Gateway:** Lets private subnets reach the public internet outbound without allowing inbound connections. **Cost trap: ~$32/month + per-GB fees!**
- **VPC Endpoint (AWS PrivateLink):** Lets private subnets talk to AWS services (S3, ECR, STS, Secrets Manager) **privately over the AWS backbone** without an IGW or NAT Gateway.
  - **Gateway Endpoint** (for S3 & DynamoDB): **100% FREE**, works via a route table entry.
  - **Interface Endpoint** (for ECR, STS, Secrets Manager, etc.): Creates an ENI with a private IP in your subnet (~$7/mo in real AWS, free in LocalStack).
- **GCP / Azure Equivalent:** Private Google Access / Azure Private Link & Service Endpoints.

### 6. Security Group (SG) vs. Network ACL (NACL)
- **Security Group (SG):** A **stateful**, allow-only virtual firewall attached to individual resources (EC2, ENIs, RDS, EKS pods). If you allow inbound HTTPS (443), return traffic is automatically allowed.
  - *Best Practice (CIS 5.4):* Lock down the VPC's **Default Security Group** to 0 ingress and 0 egress rules so nothing can use it accidentally.
  - *K8s Equivalent:* Calico / Cilium `NetworkPolicy`.
- **Network ACL (NACL):** A **stateless** firewall attached at the **Subnet** level. Supports both Allow and Deny rules, evaluated in numbered order. Because it is stateless, you must explicitly allow return ephemeral ports (`1024-65535`).

### 7. VPC Flow Logs & CloudWatch Logs
- **What it is:** **VPC Flow Logs** capture IP traffic metadata (source, destination, port, ACCEPT/REJECT) for all interfaces in your VPC and ship it to **Amazon CloudWatch Logs** (AWS's centralized log service).
- **On-Prem / GCP Equivalent:** NetFlow / Cilium Hubble / GCP VPC Flow Logs.
- **Security Rule:** Always encrypt CloudWatch Log Groups with a **KMS CMK** and set an explicit retention period (e.g., 30 days) so logs don't grow forever.

---

## Identity & Access Terms & Services

### 8. AWS IAM (Identity and Access Management)
- **IAM User (Avoid for workloads!):** A permanent identity with a username/password or static access keys (`AKIA...`). Static keys are the #1 cause of AWS breaches.
- **IAM Role (Use this everywhere!):** A temporary identity with **no password and no static keys**. Users, CI/CD pipelines, or AWS services *assume* a role and receive short-lived credentials (default 1 hour).
- **IAM Policy:** A JSON document defining `Effect` (`Allow`/`Deny`), `Action` (e.g., `s3:GetObject`), `Resource` (ARN), and optional `Condition` (e.g., `aws:SecureTransport = true`).

### 9. AWS STS (Security Token Service) & `AssumeRole`
- **What it is:** The AWS service that issues temporary, short-lived credentials (`AccessKeyId`, `SecretAccessKey`, `SessionToken`) when a principal calls `sts:AssumeRole` or authenticates via OIDC.
- **GCP / On-Prem Equivalent:** GCP Service Account Impersonation / HashiCorp Vault AWS Secrets Engine.

### 10. IAM Permission Boundary
- **What it is:** An advanced IAM policy attached to a Role that defines the **maximum permissions** that role can *ever* have.
- **Key Mental Model:**
  $$\text{Effective Permissions} = \text{Identity Policy} \cap \text{Permission Boundary}$$
- **Why it matters:** Even if someone mistakenly attaches `AdministratorAccess` to a workload role, the Permission Boundary blocks anything outside the allowed ceiling (e.g., wrong AWS region, `iam:CreateAccessKey`, or tampering with the boundary itself).
- **K8s Equivalent:** Kyverno / OPA Gatekeeper ClusterPolicy guardrail.

### 11. AWS KMS (Key Management Service) & CMK
- **What it is:** Managed cryptographic key service. A **Customer Managed Key (CMK)** is an encryption key that *you* own, control via a **Key Policy**, and rotate automatically (`enable_key_rotation = true`).
- **On-Prem / GCP Equivalent:** HashiCorp Vault Transit / GCP Cloud KMS.
