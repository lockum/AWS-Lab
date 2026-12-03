# Project 08 Notebook: Zero-SSH EC2 (`IMDSv2` + SSM) & Production RDS Databases

> **Lab Code:** [`labs/08-ec2-imdsv2-ssm-rds-patterns`](../../labs/08-ec2-imdsv2-ssm-rds-patterns/)

This notebook explains how production AWS teams manage Linux VMs (**EC2**) without SSH keys or Bastion hosts, stop SSRF metadata attacks (**IMDSv2**), and run High-Availability relational databases (**Amazon RDS**) without hardcoded passwords.

---

## 1. Hardening Amazon EC2 (Virtual Machines)

### `IMDSv1` vs. `IMDSv2` (Instance Metadata Service)
- **What IMDS is:** Every EC2 VM has a magic link-local IP (`http://169.254.169.254`) where applications running on the VM fetch temporary IAM Role credentials.
- **Why `IMDSv1` is dangerous:** `IMDSv1` uses plain `GET` requests. If a web app on EC2 has a **Server-Side Request Forgery (SSRF)** bug (or an open reverse proxy), an external attacker tricks the app into fetching `http://169.254.169.254/latest/meta-data/iam/security-credentials/` and steals the server's AWS Role!
- **How `IMDSv2` fixes it (`http_tokens = "required"`):** Requires a session-oriented `PUT` request with a custom header (`X-aws-ec2-metadata-token-ttl-seconds`) to mint a token first, plus sets an IP **TTL hop limit (`1`)** so Docker containers/proxies cannot forward metadata packets!

### AWS Systems Manager (SSM) Session Manager — Goodbye SSH Port `22`!
- **What it is:** Instead of opening TCP port `22`, managing `.pem` SSH keys, and maintaining public Bastion ("jump") hosts, the pre-installed `amazon-ssm-agent` opens an **outbound HTTPS `443`** WebSocket to AWS SSM.
- **How you connect:** `aws ssm start-session --target i-0123456789abcdef0`
- **Security wins:**
  1. **0 open inbound ports** on the EC2 Security Group!
  2. Access controlled by **AWS IAM + MFA**, not shared `.pem` files.
  3. Every shell command typed can be logged to KMS-encrypted CloudWatch Logs / S3.

### Amazon EBS (Elastic Block Store) Encryption
- **What it is:** Virtual NVMe block disks attached to EC2 (like VMware VMDKs or GCP Persistent Disks). Always set `encrypted = true` with a KMS CMK (or enable account-wide **EBS Encryption by Default**).

---

## 2. Production Relational Databases: Amazon RDS & Aurora

| Concept | What It Does in AWS | On-Prem / GCP / Azure Equivalent |
|---|---|---|
| **RDS Multi-AZ** | Keeps a **synchronous** hidden standby DB in a 2nd Availability Zone. If AZ-a fails, DNS automatically flips to AZ-b in ~60s with **zero data loss (`RPO = 0`)**. *(Note: Standby cannot serve read queries!)* | Patroni / Synchronous Streaming Replication / Cloud SQL HA |
| **RDS Read Replicas** | **Asynchronous** copies of the DB (same or cross-region) used to offload heavy `SELECT` read traffic. | Async Read Standby |
| **`manage_master_user_password = true`** | RDS generates the master DB password itself and stores/rotates it directly inside **AWS Secrets Manager** — **Terraform never sees or stores the plaintext password in `.tfstate`!** | Vault Database Secrets Engine |
| **IAM Database Authentication** | Microservices authenticate to PostgreSQL/MySQL using a **15-minute cryptographic STS token** (`rds-db:connect`) instead of a static password! | GCP Cloud SQL IAM DB Auth / Entra ID Token Auth |
