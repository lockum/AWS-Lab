# Project 11 Notebook: End-to-End Kubernetes GitOps on AWS — Architecture, Networking & DevSecOps Deep-Dive

> **Lab Code:** [`labs/11-eks-gitops-argocd-eso`](../../labs/11-eks-gitops-argocd-eso/)

This document is the complete engineering breakdown of **Project 11**: how AWS services, Kubernetes GitOps (**Argo CD**), secret synchronization (**External Secrets Operator**), **L3–L7 AWS networking**, and **AWS DevSecOps** fit together into one production architecture.

---

## 1. Master Architecture Schema (How Every Piece Connects)

```mermaid
flowchart TB
  %% ==================== DEVSECOPS & GIT ====================
  subgraph DevSecOps["1. AWS DevSecOps & GitOps Plane (Zero Static Keys, Zero Secrets in Git)"]
    Dev["Engineer<br/>(git commit & push)"] --> GH["GitHub Repo<br/>(lockum/AWS-Lab)"]
    GH --> CI["GitHub Actions Gate<br/>(terraform fmt, validate, TFLint, Trivy)"]
    CI -. "OIDC JWT (Lab 03)<br/>No Stored AWS Passwords" .-> IAM_CI["AWS IAM OIDC Role"]
  end

  %% ==================== AWS CLOUD SERVICES ====================
  subgraph AWS["2. AWS Cloud Services (LocalStack :4566 Locally / Real AWS in Prod)"]
    KMS["AWS KMS CMK<br/>(alias/aws-lab-sandbox-gitops)<br/>Auto-Rotation + kms:ViaService"]
    SM["AWS Secrets Manager<br/>(aws-lab-sandbox/gitops/app-runtime)<br/>Stores DB Endpoint & Runtime Secrets"]
    PodID["AWS IAM Roles (EKS Pod Identity)<br/>- eso-controller-role<br/>- external-dns-role"]
    R53["Amazon Route 53<br/>(gitops.internal.aws-lab.local)"]
    ALB["AWS Application Load Balancer<br/>(Public Edge Subnet — TLS 1.3)"]

    KMS -. "Envelope Encrypts" .-> SM
  end

  %% ==================== KUBERNETES CLUSTER ====================
  subgraph K8s["3. Kubernetes Cluster (kind Locally / Private Amazon EKS in Prod)"]
    subgraph NS_Argo["Namespace: argocd"]
      Argo["Argo CD Controller & UI<br/>(Pulls Outbound over HTTPS 443)"]
    end

    subgraph NS_ESO["Namespace: external-secrets"]
      ESO["External Secrets Operator (ESO)<br/>Controller"]
    end

    subgraph NS_Platform["Namespace: platform (Workload Tier)"]
      CM["ConfigMap:<br/>gitops-app-config"]
      SS["SecretStore:<br/>aws-secretsmanager-store"]
      ES["ExternalSecret:<br/>aws-runtime-externalsecret"]
      K8sSec["Native K8s Secret:<br/>aws-runtime-secret<br/>(Auto-Created by ESO, Not in Git!)"]
      Init["InitContainer (busybox UID 101)<br/>Merges Pod Info + ConfigMap + AWS Secret"]
      App["2x App Pods (nginx UID 101)<br/>ReadOnlyRootFS, Drop ALL Caps"]
      Svc["ClusterIP Service (:8080)<br/>+ ALB Ingress"]

      ES --> SS
      Init -- "Renders HTML into emptyDir" --> App
      CM -- "Env Vars" --> Init
      K8sSec -- "Decrypted AWS Env Vars" --> Init
      Svc --> App
    end
  end

  %% ==================== CROSS-PLANE FLOWS ====================
  Argo == "1. Pulls Manifests (Every 3m / Manual Sync)" ==> GH
  Argo == "2. Applies Declarative YAMLs" ==> CM & ES & Svc & App
  ESO == "3. Watches ExternalSecret & Authenticates" ==> PodID
  ESO == "4. GetSecretValue + KMS Decrypt" ==> SM
  ESO == "5. Writes Native K8s Secret" ==> K8sSec
  R53 -. "Resolves DNS (Prod)" .-> ALB
  ALB -. "Routes L7 HTTPS to Pod IPs (Prod)" .-> Svc
```

---

## 2. Step-by-Step: Which Components Are Deployed & How the App Works

### Layer A — Provisioned in AWS by Terraform ([`main.tf`](../../labs/11-eks-gitops-argocd-eso/main.tf) & [`iam.tf`](../../labs/11-eks-gitops-argocd-eso/iam.tf))
1. **`aws_kms_key.gitops` (`alias/aws-lab-sandbox-gitops`):** Customer Managed Key with annual auto-rotation and a `kms:ViaService = secretsmanager.eu-central-1.amazonaws.com` condition so the key can *only* decrypt via Secrets Manager.
2. **`aws_secretsmanager_secret.gitops_app` (`aws-lab-sandbox/gitops/app-runtime`):** Holds the sensitive JSON payload (`db_engine`, `db_endpoint`, `kms_key_alias`, `secret_origin`) encrypted at rest by KMS.
3. **`aws_iam_role.eso_controller` & `aws_iam_role.external_dns`:** Production **EKS Pod Identity** IAM roles (`pods.eks.amazonaws.com`) granting External Secrets Operator read access to *only* that single secret ARN, and ExternalDNS access to *only* the approved Route 53 Hosted Zone.

### Layer B — Platform Controllers Installed in Kubernetes
4. **Argo CD (`namespace: argocd`):** Continuous Delivery GitOps controller watching `https://github.com/lockum/AWS-Lab.git` (`path: labs/11-eks-gitops-argocd-eso/gitops-app`). Includes `prune: true` (deletes orphaned resources removed from Git) and `selfHeal: true` (reverts manual `kubectl edit` drift).
5. **External Secrets Operator (`namespace: external-secrets`):** Watches `ExternalSecret` custom resources across the cluster and reconciles them every `15s` against AWS Secrets Manager.

### Layer C — Application Workload Synced by Argo CD (`namespace: platform`)
6. **`ConfigMap` (`gitops-app-config`):** Stores non-sensitive configuration (`APP_BANNER`, `GITOPS_ENVIRONMENT`) safely versioned in Git.
7. **`SecretStore` (`aws-secretsmanager-store`) & `ExternalSecret` (`aws-runtime-externalsecret`):** Declarative pointer telling ESO *which* AWS Secrets Manager key properties (`db_engine`, `db_endpoint`, etc.) to fetch. **Zero secret values exist in Git!**
8. **Generated `Secret` (`aws-runtime-secret`):** Created dynamically inside Kubernetes by ESO after calling AWS `secretsmanager:GetSecretValue` + `kms:Decrypt`.
9. **`Deployment` (`gitops-visual-dashboard`, 2 Replicas):**
   - **`initContainer` (`render-dashboard`):** Runs once at pod startup as non-root UID `101`. Reads Kubernetes Downward API (`POD_NAME`, `POD_IP`), `gitops-app-config`, and `aws-runtime-secret`, writes `/work-html/index.html` into an in-memory/ephemeral `emptyDir` volume, and exits cleanly.
   - **Main Container (`nginx-dashboard`):** Runs `nginxinc/nginx-unprivileged:1.27-alpine` as UID `101` with `readOnlyRootFilesystem: true` and all Linux capabilities dropped (`ALL`), serving the rendered dashboard on port `8080`.
10. **`Service` & `Ingress` (`gitops-visual-dashboard`):** Internal `ClusterIP` service + `alb` `Ingress` spec carrying **AWS Load Balancer Controller** and **ExternalDNS** annotations.

---

## 3. Networking Deep-Dive: How Packets Actually Flow

### Data Path 1: North-South User Traffic (`Browser -> Pod`)

| Hop | Local `$0` Hybrid Lab (`kind` + Mac) | Real Production AWS (`Amazon EKS` + `VPC`) |
|---|---|---|
| **1. DNS** | `localhost` (`127.0.0.1`) | **Route 53** (`gitops.internal.aws-lab.local` created automatically by **ExternalDNS**) |
| **2. L7 Entry** | `kubectl port-forward` (`8090 -> 8080`) | **AWS Application Load Balancer (ALB)** in **Public Edge** or Internal Subnets (provisioned automatically from `Ingress` by **AWS Load Balancer Controller**) |
| **3. K8s Routing** | `ClusterIP` Service (`kube-proxy` iptables) | **`target-type: ip`** — AWS ALB bypasses `NodePort` and sends packets **directly to the Pod's private VPC IP** (via `aws-vpc-cni`!) |
| **4. Pod Firewall** | K8s `NetworkPolicy` | **Security Group Chaining** (`ALB SG -> EKS Node/Pod SG` on TCP `8080`) |

### Data Path 2: Control-Plane AWS API Traffic (`ESO Pod -> AWS Secrets Manager`)

```mermaid
flowchart LR
  subgraph Local["Local Hybrid Networking (How Lab 11 Connected Docker Networks)"]
    ESOPod1["ESO Pod<br/>(10.244.0.x inside kind)"] --> SvcBridge["K8s Service + Endpoints<br/>localstack-bridge:4566"]
    SvcBridge --> DockerBridge["Docker 'kind' Network IP<br/>(172.19.0.x)"]
    DockerBridge --> LS["LocalStack Container<br/>(:4566 Secrets Manager)"]
  end

  subgraph Prod["Real AWS Zero-Trust Networking (No NAT Gateway Needed!)"]
    ESOPod2["ESO Pod in Private App Subnet<br/>(10.30.11.x via VPC CNI)"] --> VPCE["Interface VPC Endpoint<br/>(AWS PrivateLink ENI :443)"]
    VPCE --> RealSM["Real AWS Secrets Manager<br/>& AWS KMS (Private Backbone)"]
  end
```

- **Why the Local Bridge Was Needed:** Inside a Kubernetes Pod, `localhost:4566` refers to the Pod's own network namespace, not your Mac! Connecting `aws-lab-localstack` onto the `kind` Docker network and mapping its container IP (`172.19.0.x`) to `Service/localstack-bridge` created a private L3 route between Kubernetes and LocalStack.
- **How Real AWS Does This Securely:** On Amazon EKS inside your **Private App Subnets** (Labs 01 & 07), ESO reaches `secretsmanager.eu-central-1.amazonaws.com` over HTTPS `443` through an **Interface VPC Endpoint (AWS PrivateLink)** — traffic never touches the public internet or a paid NAT Gateway!

### Data Path 3: Pull-Based GitOps Traffic (`Argo CD -> GitHub`)
- Notice that **GitHub never connects inbound to Kubernetes**!
- Your EKS API server stays **100% private** (`endpoint_public_access = false`, Lab 05). **Argo CD** sits *inside* the private cluster and initiates an **outbound HTTPS `443` pull** to `github.com/lockum/AWS-Lab.git`. Zero firewall holes opened inbound, and zero `kubeconfig` admin tokens stored in CI/CD!

---

## 4. How AWS DevSecOps Played a Role at Every Stage

| Lifecycle Stage | Threat / Failure Mode | AWS DevSecOps Control Implemented |
|---|---|---|
| **1. Code & Commit** | Developer commits hardcoded DB credentials or broken YAML/HCL to Git | **Zero Secrets in Git:** Only `ExternalSecret` key references live in Git; real values live in KMS-encrypted **AWS Secrets Manager**. |
| **2. Pull Request (Shift-Left)** | Misconfigured S3 bucket, privileged root container, or invalid Terraform | **GitHub Actions Gate (`terraform-security.yml`):** Runs `terraform fmt`, `validate`, `tflint`, and **`trivy config`** across *both* `.tf` and Kubernetes `.yaml` files (`0` HIGH/CRITICAL allowed). |
| **3. CI/CD to AWS Auth** | Leaked static `AWS_ACCESS_KEY_ID` in GitHub Secrets | **Keyless OIDC Federation (Lab 03):** Short-lived JWTs pinned to exact `repo:lockum/AWS-Lab`, split into Read-Only `plan` vs. Protected `apply` roles + IAM Permission Boundaries. |
| **4. Kubernetes to AWS Auth** | Giving Worker Node IAM Role broad `secretsmanager:*` permissions | **EKS Pod Identity (Labs 05 & 11):** Only the `external-secrets` controller ServiceAccount assumes `eso-controller-role`, scoped to 1 secret ARN + `kms:ViaService`. |
| **5. Container Runtime** | Container escape or reverse-shell file tampering inside Pod | **PSS-Restricted Hardening:** Non-root (`UID 101`), `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `drop: ["ALL"]`, `seccompProfile: RuntimeDefault`, `automountServiceAccountToken: false`. |
| **6. Post-Deploy Drift (Shift-Right)** | Manual `kubectl edit` in K8s OR rogue click in AWS Console | **Dual Self-Healing:** **Argo CD (`selfHeal: true`)** reverts unauthorized K8s drift; **EventBridge + Lambda (Lab 04)** reverts AWS drift; **CloudTrail + CIS CloudWatch Alarms (Lab 06)** alert SOC on tampering. |
