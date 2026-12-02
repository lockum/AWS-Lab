# AWS Rosetta Stone: On-Prem K8s, GCP & Azure DevOps → AWS

Use this reference notebook to map concepts you already master in **On-Premises Kubernetes**, **GCP**, and **Azure DevOps** directly to their **AWS** equivalents.

---

## 1. Networking & Zero-Trust

| Concept | On-Prem / Kubernetes | GCP | AWS | Key AWS Nuance |
|---|---|---|---|---|
| Virtual Network | VLAN / VRF | VPC (**Global**) | VPC (**Regional**) | Unlike GCP, AWS VPCs are **per-region**; subnets are **per-AZ**. |
| Private Service Access | Internal Service / Envoy | Private Google Access / Private Service Connect | **VPC Endpoints** (Gateway for S3/DynamoDB, Interface/PrivateLink for others) | **S3 & DynamoDB Gateway Endpoints are FREE** — always use them instead of NAT Gateways. |
| Stateful Firewall | Calico / Cilium NetworkPolicy | VPC Firewall Rules | **Security Groups (SG)** | Stateful, allow-only, attached to ENIs (instances/endpoints). |
| Stateless L3/L4 ACL | Router ACL / iptables | Hierarchical Firewall Policies | **Network ACL (NACL)** | Stateless (must allow return ephemeral ports), attached to Subnets. |
| Outbound Internet | Corporate Proxy / Egress GW | Cloud NAT | **NAT Gateway** (Avoid in free labs — ~$32/mo!) | Use VPC Endpoints for AWS APIs; skip NAT GW in free labs. |
| DNS | CoreDNS / Bind | Cloud DNS | **Route 53** | Private Hosted Zones integrate cleanly with VPCs. |

---

## 2. Identity, Access & Secrets

| Concept | On-Prem / Kubernetes | GCP | AWS | Key AWS Nuance |
|---|---|---|---|---|
| Human / Machine Identity | Keycloak / ServiceAccount | IAM User / Service Account | **IAM Role** (preferred) / IAM Identity Center | Never use long-lived IAM User access keys; assume short-lived **IAM Roles** via STS. |
| Org-Wide Guardrails | OPA / Kyverno ClusterPolicy | Organization Policies | **SCPs** (Org-level) & **IAM Permission Boundaries** (Role-level) | A Permission Boundary caps the *maximum* permissions a role can ever have, even if an admin attaches `AdministratorAccess`. |
| CI/CD Keyless Auth | Vault JWT / OIDC | Workload Identity Federation | **IAM OIDC Provider + STS `AssumeRole`** | GitHub Actions passes an OIDC JWT (`id-token: write`); AWS swaps it for short-lived STS tokens. Zero stored secrets! |
| K8s Pod Auth | K8s SA + Vault Agent | GKE Workload Identity | **EKS Pod Identity** (modern) / IRSA | EKS Pod Identity simplifies cross-account role mapping without per-cluster OIDC providers. |
| Secrets Management | HashiCorp Vault | Secret Manager | **AWS Secrets Manager** / **SSM Parameter Store** | SSM Parameter Store (Standard) is **free**; Secrets Manager adds automatic rotation (~$0.40/secret/mo in real AWS). |
| Encryption Keys | Vault Transit / HSM | Cloud KMS | **AWS KMS** (Customer Managed Keys - CMK) | Always enable `enable_key_rotation = true` on CMKs. |

---

## 3. CI/CD, Containers & Platform Engineering

| Concept | On-Prem / Kubernetes | GCP | Azure DevOps | AWS |
|---|---|---|---|---|
| CI/CD Pipelines | GitLab CI / Argo Workflows | Cloud Build | Azure Pipelines | **GitHub Actions** / GitLab CI / AWS CodePipeline |
| Container Registry | Harbor / Nexus | Artifact Registry | ACR | **Amazon ECR** (enable immutable tags + scan-on-push + KMS) |
| Managed Kubernetes | kubeadm / Rancher / OpenShift | GKE | AKS | **Amazon EKS** |
| GitOps | Argo CD / Flux | Config Sync | Flux Extension | **Argo CD / Flux on EKS** |
| Policy-as-Code & Drift | Kyverno / Gatekeeper | Organization Policy / Forseti | Azure Policy | **AWS Config + EventBridge + Lambda** |
| Audit & Observability | K8s Audit + Falco + Loki | Cloud Audit Logs + Logging | Azure Monitor / Activity Log | **CloudTrail + CloudWatch Logs + GuardDuty** |

---

## 4. Mental Model Shift: GCP vs AWS (Quick Reminders)
1. **Everything is Regional in AWS** (except IAM, CloudFront, Route 53, and S3 bucket names which are globally unique). Always double-check `region` and `availability_zone`.
2. **IAM Evaluation Logic:**
   - Default = **Implicit Deny**
   - Any **Explicit Deny** (in SCP, Resource Policy, Permission Boundary, or Identity Policy) **always wins**
   - Effective permissions = **Intersection** of Identity Policy ∩ Permission Boundary ∩ SCP
3. **Resource Policies exist on AWS resources:** Unlike GCP where IAM is mostly hierarchy-based, S3 buckets, KMS keys, SQS queues, and VPC Endpoints have their own **Resource Policies** (like S3 Bucket Policies or KMS Key Policies) that work alongside IAM Policies.
