# Lab 05: Hardened Amazon ECR & Kubernetes Pod Identity Patterns (Pod Identity vs. IRSA)

> **New to these AWS terms?** Read the **[Project 05 Study Guide ("What Is What")](../../docs/projects/05-containers-ecr-eks-patterns.md)** first for plain-English explanations of Amazon ECR, EKS networking, and why AWS created **EKS Pod Identity** to simplify **IRSA**.

Since you already work with **on-premises Kubernetes**, this lab translates your **Harbor + Vault K8s Auth / GKE Workload Identity** skills directly into **AWS Containers & EKS** — 100% runnable for **$0** in LocalStack:

1. **Supply-Chain Hardened Amazon ECR (`aws-lab-sandbox/payments-api`):**
   - `IMMUTABLE` image tags (blocks attackers or broken pipelines from overwriting `:v1.0.0` or `:latest`).
   - `scan_on_push = true` + **KMS Customer Managed Key** layer encryption.
   - **Repository Policy** locking image push strictly to `ecr-ci-publisher` and image pull strictly to `eks-node-puller`.
   - **Lifecycle Policy** expiring untagged images after 7 days and keeping the last 30 `v*` releases.
2. **Both Kubernetes Pod-to-AWS Keyless Auth Patterns (100% Deployed in LocalStack IAM!):**
   - **Pattern A — Modern EKS Pod Identity (`eks-pod-identity-app`):** Trusts `pods.eks.amazonaws.com` (`sts:AssumeRole` + `sts:TagSession`). Zero per-cluster OIDC setup; one role works cleanly across multiple clusters!
   - **Pattern B — Classic IRSA (`eks-irsa-app`):** Registers an EKS OIDC Provider and locks `sts:AssumeRoleWithWebIdentity` strictly to `system:serviceaccount:platform:payments-api`.
3. **Production EKS Control Plane Blueprint (`eks_blueprint.tf`):**
   - Complete CIS-hardened `aws_eks_cluster` (all 5 control-plane audit logs, private-only API endpoint, KMS etcd secret encryption, and `aws_eks_pod_identity_association`), safely gated behind `deploy_eks_control_plane = false` so you never get surprised by AWS's $73/mo EKS control plane fee, while **Trivy still scans every line**!
4. **PSS-Restricted Kubernetes Manifest (`k8s/deployment.yaml`):**
   - Non-root (`10001`), `readOnlyRootFilesystem: true`, `drop: ["ALL"]`, `seccompProfile: RuntimeDefault` — also scanned by `make scan`!

---

## Architecture: ECR Supply Chain & Pod Identity vs. IRSA

```mermaid
flowchart TB
  subgraph SupplyChain["Container Supply Chain"]
    CI["CI Publisher Role"] -- "ecr:PutImage (IMMUTABLE)" --> ECR["Hardened Amazon ECR<br/>(Scan-on-Push + KMS CMK)"]
    ECR -- "ecr:BatchGetImage" --> Node["EKS Worker Node Role"]
  end

  subgraph K8s["Kubernetes Namespace: platform (PSS: restricted)"]
    Pod["Pod: payments-api<br/>SA: payments-api<br/>(Non-Root, ReadOnlyFS)"]
  end

  subgraph AuthA["Pattern A: Modern EKS Pod Identity (Recommended)"]
    Agent["EKS Pod Identity Agent"] --> RoleA["IAM Role: eks-pod-identity-app<br/>Trusts: pods.eks.amazonaws.com"]
  end

  subgraph AuthB["Pattern B: Classic IRSA"]
    OIDC["Per-Cluster EKS OIDC Provider"] --> RoleB["IAM Role: eks-irsa-app<br/>sub = system:serviceaccount:platform:payments-api"]
  end

  SSM["KMS-Encrypted SSM Parameter<br/>/platform/.../payments-api/db-host"]

  Pod --> Agent
  Pod -. "or JWT" .-> OIDC
  RoleA -- "Least-Privilege Read" --> SSM
  RoleB -- "Least-Privilege Read" --> SSM
```

---

## On-Prem / Kubernetes / GCP / Azure Mapping

| AWS Resource in This Lab | On-Prem / K8s Equivalent | GCP Equivalent | Azure Equivalent |
|---|---|---|---|
| `aws_ecr_repository` (`IMMUTABLE` + KMS) | Harbor (Immutable Tag Rules + Trivy) | GCP Artifact Registry (Immutable + CMEK) | Azure Container Registry (ACR) |
| **EKS Pod Identity** (`pods.eks.amazonaws.com`) | Vault Agent / SPIRE Workload Identity | GKE Fleet Workload Identity | AKS Workload Identity |
| **IRSA** (Per-cluster OIDC + SA annotation) | K8s Projected SA Token → Vault JWT Auth | Classic GKE Workload Identity | Classic AAD Pod Identity / OIDC |
| `aws_eks_cluster` (`encryption_config` KMS) | `kube-apiserver` `--encryption-provider-config` | GKE Application-Layer Secrets Encryption | AKS KMS etcd Encryption |

---

## How to Run & Verify (100% Free via LocalStack)

```bash
cd labs/05-containers-ecr-eks-patterns
make init
make validate
make scan      # Scans BOTH Terraform AND k8s/deployment.yaml with Trivy!
make apply
make verify
```

### Tear Down
```bash
make destroy
```

---

## Interview Talking Points (Senior Platform / Kubernetes on AWS)
- **Why did AWS introduce EKS Pod Identity when IRSA already existed?**
  1. **No OIDC chicken-and-egg in Terraform:** With IRSA, each EKS cluster has a unique OIDC URL (`oidc.eks.../id/ABC`), meaning you must create the EKS cluster *before* you can write IAM Role Trust Policies — and AWS accounts have a hard limit of 100 IAM OIDC providers.
  2. **Multi-cluster role reuse:** With **EKS Pod Identity**, the IAM Role simply trusts `pods.eks.amazonaws.com`, and `aws_eks_pod_identity_association` binds `(cluster, namespace, serviceaccount) -> role` cleanly via the EKS API!
- **Why never give permissions to the EKS Worker Node IAM Role?** Every pod scheduled on an EC2 node can reach EC2 Instance Metadata (`169.254.169.254`) unless blocked (`IMDSv2 hop limit = 1`). Granting app S3/DB permissions to the Node Role violates least privilege — every pod on that node would inherit them! Always scope permissions per-`ServiceAccount` via EKS Pod Identity or IRSA.
