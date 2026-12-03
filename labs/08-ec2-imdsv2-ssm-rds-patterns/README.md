# Lab 08: Zero-SSH EC2 (`IMDSv2` + SSM Session Manager) & Multi-AZ RDS Patterns

> **Read First:** **[Project 08 Study Guide ("What Is What")](../../docs/projects/08-ec2-imdsv2-ssm-rds-patterns.md)** — plain-English breakdown of `IMDSv1` vs. `IMDSv2`, SSM Session Manager vs. SSH Bastions, Multi-AZ RDS vs. Read Replicas, and Passwordless IAM Database Authentication.

This lab covers **production compute and relational database security** on AWS:
1. **Zero-SSH EC2 Instance (`zero-ssh-app-node`):**
   - **No SSH Key Pair (`KeyName = None`)** and **0 inbound ports** on its Security Group! Engineers connect exclusively over IAM-audited **SSM Session Manager** (`aws ssm start-session`).
   - **IMDSv2 Enforced (`http_tokens = "required"`, `hop_limit = 1`)** — blocks SSRF attacks from stealing EC2 metadata credentials.
   - **KMS-Encrypted `gp3` Root EBS Volume** with `ebs_optimized = true`.
2. **Passwordless Database Connectivity (`rds-db:connect`):**
   - Instance Profile grants `rds-db:connect` strictly for user `app_iam_user`, allowing short-lived 15-minute STS database logins without static DB passwords.
3. **Production Multi-AZ RDS PostgreSQL Blueprint ([`rds_blueprint.tf`](./rds_blueprint.tf) — Scanned by Trivy!):**
   - `multi_az = true` (synchronous standby failover with `RPO = 0`), `manage_master_user_password = true` (AWS rotates master secret inside Secrets Manager — never stored in `.tfstate`!), `iam_database_authentication_enabled = true`, KMS encryption, and Performance Insights.

---

## Architecture

```mermaid
flowchart LR
  Eng["Platform Engineer<br/>(aws ssm start-session)"] -- "IAM Auth over HTTPS" --> SSM["AWS Systems Manager<br/>Session Manager"]

  subgraph VPC["3-AZ Compute & DB VPC (10.60.0.0/16)"]
    EC2["Zero-SSH EC2 Node<br/>(IMDSv2 Required, Hop=1,<br/>0 Inbound Ports, KMS EBS)"]
    RDS["Multi-AZ RDS PostgreSQL<br/>(Isolated DB Subnets,<br/>KMS + Secrets Manager Master)"]
    EC2 -- "Outbound HTTPS 443" --> SSM
    EC2 -- "TCP 5432 + 15-min STS Token<br/>(rds-db:connect)" --> RDS
  end
```

---

## How to Run & Verify (100% Free via LocalStack)

```bash
cd labs/08-ec2-imdsv2-ssm-rds-patterns
make init
make validate
make scan
make apply
make verify
```

---

## Architectural Takeaways & Production Knowledge
- **Why `http_put_response_hop_limit = 1` on EC2 (and `2` on EKS Nodes)?** Hop limit `1` ensures the IMDSv2 token response cannot cross a Linux bridge/router hop (blocking Docker containers on a plain EC2 host from reaching host metadata). On EKS worker nodes using Pod Identity/IRSA, set `1` (or `2` only if legacy bridge-mode pods explicitly require metadata).
- **Why `manage_master_user_password = true` on RDS?** Historically, passing `password = var.db_password` wrote the master database password in **cleartext** inside `terraform.tfstate`! Setting `manage_master_user_password = true` delegates password generation and automatic rotation directly to AWS RDS + Secrets Manager.
