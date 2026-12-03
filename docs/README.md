# AWS-Lab Learning Notebook (`docs/`)

Your structured AWS study guide and "what is what" reference, organized into **Core Foundations** and **Project-by-Project Guides**.

---

## Core Foundations
- **[AWS Rosetta Stone](./foundations/aws-rosetta-stone.md)** — Translates On-Prem Kubernetes, GCP, and Azure DevOps concepts directly into AWS equivalents.
- **[Zero-Cost & Free-Tier Guardrails](./foundations/free-tier-guardrails.md)** — LocalStack vs. Real AWS rules, cost traps to avoid, and safe billing alerts.

---

## Project Guides ("What Is What" — Terms & Services by Lab)

| Project | Notebook Guide | Lab Folder | Core AWS Services Covered |
|---|---|---|---|
| **Project 01** | [VPC, Private Networking & IAM Foundations](./projects/01-foundations-vpc-iam.md) | [`labs/01-foundations-vpc-iam`](../labs/01-foundations-vpc-iam/) | VPC, Subnets, AZs, Route Tables, VPC Endpoints, Security Groups, NACLs, Flow Logs, IAM Roles, STS, Permission Boundaries |
| **Project 02** | [Encryption, Hardened Storage & Secrets](./projects/02-kms-s3-secrets.md) | [`labs/02-kms-s3-secrets`](../labs/02-kms-s3-secrets/) | KMS (CMK & Envelope Encryption), S3 (Public Access Block, Bucket Policies, Versioning), Secrets Manager vs. SSM Parameter Store |
| **Project 03** | [Keyless CI/CD with GitHub Actions OIDC](./projects/03-keyless-cicd-oidc.md) | [`labs/03-keyless-cicd-oidc`](../labs/03-keyless-cicd-oidc/) | IAM OIDC Identity Provider, STS `AssumeRoleWithWebIdentity`, Trust Policies, Session Policies |
| **Project 04** | [Policy-as-Code & Auto-Remediation](./projects/04-policy-as-code-remediation.md) | `labs/04-policy-as-code-remediation` *(Planned)* | EventBridge, AWS Lambda, AWS Config, IAM Execution Roles |
| **Project 05** | [Containers, ECR & EKS Security Patterns](./projects/05-containers-ecr-eks-patterns.md) | `labs/05-containers-ecr-eks-patterns` *(Planned)* | Amazon ECR, Amazon EKS, EKS Pod Identity vs. IRSA, Managed Node Groups vs. Fargate |
| **Project 06** | [Audit Logging & Threat Detection](./projects/06-observability-cloudtrail.md) | `labs/06-observability-cloudtrail` *(Planned)* | CloudTrail, CloudWatch Logs, Amazon GuardDuty, AWS Security Hub |
