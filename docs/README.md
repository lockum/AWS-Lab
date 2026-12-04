# AWS-Lab Learning Notebook (`docs/`)

Your structured AWS study guide and "what is what" reference, organized into **Core Foundations** and **Project-by-Project Guides**.

---

## Core Foundations & Platform Schema
- **[AWS Architecture & Troubleshooting Handbook](./foundations/aws-troubleshooting-and-architecture-guide.md)** — The **7-Layer `AccessDenied` Debugging Checklist**, L3/L4 timeout checklist, and production design rules.
- **[Master Platform Schema & Roadmap](./foundations/platform-roadmap.md)** — End-to-end visual architecture diagram showing how all 10 labs connect into one enterprise AWS Platform.
- **[AWS Rosetta Stone](./foundations/aws-rosetta-stone.md)** — Translates On-Prem Kubernetes, GCP, and Azure DevOps concepts directly into AWS equivalents.
- **[Zero-Cost & Free-Tier Guardrails](./foundations/free-tier-guardrails.md)** — LocalStack vs. Real AWS rules, cost traps to avoid, and safe billing alerts.

---

## Visual Progression Roadmap

```mermaid
flowchart LR
  L1["01: 3-AZ VPC & IAM<br/>(Ready)"] --> L2["02: KMS, S3 & Secrets<br/>(Ready)"]
  L2 --> L3["03: Keyless OIDC CI/CD<br/>(Ready)"]
  L3 --> L4["04: Auto-Remediation<br/>(Ready)"]
  L4 --> L5["05: ECR & EKS<br/>(Ready)"]
  L5 --> L6["06: CloudTrail & SIEM<br/>(Ready)"]
  L6 --> L7["07: AWS Networking Deep-Dive<br/>(Ready)"]
```

---

## Project Guides ("What Is What" — Terms & Services by Lab)

| Project | Notebook Guide | Lab Folder | Core AWS Services Covered |
|---|---|---|---|
| **Project 01** | [VPC, Private Networking & IAM Foundations](./projects/01-foundations-vpc-iam.md) | [`labs/01-foundations-vpc-iam`](../labs/01-foundations-vpc-iam/) | VPC, Subnets, AZs, Route Tables, VPC Endpoints, Security Groups, NACLs, Flow Logs, IAM Roles, STS, Permission Boundaries |
| **Project 02** | [Encryption, Hardened Storage & Secrets](./projects/02-kms-s3-secrets.md) | [`labs/02-kms-s3-secrets`](../labs/02-kms-s3-secrets/) | KMS (CMK & Envelope Encryption), S3 (Public Access Block, Bucket Policies, Versioning), Secrets Manager vs. SSM Parameter Store |
| **Project 03** | [Keyless CI/CD with GitHub Actions OIDC](./projects/03-keyless-cicd-oidc.md) | [`labs/03-keyless-cicd-oidc`](../labs/03-keyless-cicd-oidc/) | IAM OIDC Identity Provider, STS `AssumeRoleWithWebIdentity`, Plan/Apply Role Separation, S3 Remote State |
| **Project 04** | [Policy-as-Code & Auto-Remediation](./projects/04-policy-as-code-remediation.md) | [`labs/04-policy-as-code-remediation`](../labs/04-policy-as-code-remediation/) | EventBridge, AWS Lambda (Python 3.12 + X-Ray), SNS Alerts, SQS Dead-Letter Queue, AWS Config |
| **Project 05** | [Containers, ECR & EKS Security Patterns](./projects/05-containers-ecr-eks-patterns.md) | [`labs/05-containers-ecr-eks-patterns`](../labs/05-containers-ecr-eks-patterns/) | Amazon ECR, Amazon EKS, EKS Pod Identity vs. IRSA, Hardened K8s PSS Manifests |
| **Project 06** | [Audit Logging & Threat Detection](./projects/06-observability-cloudtrail.md) | [`labs/06-observability-cloudtrail`](../labs/06-observability-cloudtrail/) | CloudTrail, CloudWatch Logs & CIS Metric Alarms, GuardDuty, Security Hub |
| **Project 07** | [Complete AWS Networking Deep-Dive](./projects/07-aws-networking-deep-dive.md) | [`labs/07-aws-networking-deep-dive`](../labs/07-aws-networking-deep-dive/) | Public/Private/Isolated Subnets, IGW/NAT, ALB vs. NLB, Route 53 Private DNS, VPC Peering vs. Transit Gateway, On-Prem VPN & Direct Connect |
| **Project 08** | [Zero-SSH EC2 & Production RDS Databases](./projects/08-ec2-imdsv2-ssm-rds-patterns.md) | [`labs/08-ec2-imdsv2-ssm-rds-patterns`](../labs/08-ec2-imdsv2-ssm-rds-patterns/) | EC2 (`IMDSv2`), SSM Session Manager, Encrypted EBS, RDS Multi-AZ, IAM DB Auth |
| **Project 09** | [Serverless API Gateway, Lambda & DynamoDB](./projects/09-serverless-apigw-lambda-dynamodb.md) | [`labs/09-serverless-apigw-lambda-dynamodb`](../labs/09-serverless-apigw-lambda-dynamodb/) | API Gateway (`REST` vs `HTTP`), Lambda, DynamoDB (`PAY_PER_REQUEST` + `PITR`) |
| **Project 10** | [Multi-Account AWS Orgs, SCPs & Golden Modules](./projects/10-orgs-scps-and-reusable-modules.md) | [`labs/10-orgs-scps-and-reusable-modules`](../labs/10-orgs-scps-and-reusable-modules/) | AWS Organizations, OUs, Service Control Policies (`SCPs`), Reusable `modules/` |
| **Project 11** | [Visual EKS GitOps (`GitHub -> Argo CD -> K8s + ESO`)](./projects/11-eks-gitops-argocd-eso.md) | [`labs/11-eks-gitops-argocd-eso`](../labs/11-eks-gitops-argocd-eso/) | Argo CD, External Secrets Operator (`ESO`), AWS Load Balancer Controller, ExternalDNS, Karpenter |
