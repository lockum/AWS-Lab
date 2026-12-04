# Project 11 Notebook: Production Kubernetes GitOps on AWS (`GitHub -> Argo CD -> EKS`)

> **Lab Code:** [`labs/11-eks-gitops-argocd-eso`](../../labs/11-eks-gitops-argocd-eso/)

This guide maps your exact on-premises **`GitLab -> Argo CD -> Kubernetes`** workflow into **production Amazon EKS** — explaining every AWS controller that connects Kubernetes resources to real AWS infrastructure.

---

## 1. End-to-End AWS GitOps Architecture

```mermaid
flowchart TB
  subgraph Git["GitHub Repository (lockum/AWS-Lab)"]
    Manifests["gitops-app/<br/>Deployment, Service,<br/>ConfigMap, ExternalSecret"]
  end

  subgraph K8s["Kubernetes Cluster (kind Locally / Amazon EKS in Prod)"]
    Argo["Argo CD<br/>(https://localhost:8080)"]
    ESO["External Secrets Operator<br/>(AWS Glue #1)"]
    K8sSec["Native K8s Secret<br/>(Auto-Synced in RAM/etcd)"]
    Pod["Visual Web App Pods (x2)<br/>(http://localhost:8090)"]
    LBC["AWS Load Balancer Controller<br/>(AWS Glue #2 — Real EKS)"]
    ExtDNS["ExternalDNS<br/>(AWS Glue #3 — Real EKS)"]
    Karp["Karpenter<br/>(AWS Glue #4 — Real EKS)"]

    Argo -- "1. Syncs YAMLs" --> Manifests
    Argo -- "2. Creates" --> ESO & Pod
    ESO -- "4. Renders" --> K8sSec --> Pod
  end

  subgraph AWS["AWS Services (LocalStack Locally / Real AWS in Prod)"]
    SM["AWS Secrets Manager + KMS CMK<br/>(DB Host, Engine, Tier)"]
    ALB["AWS Application Load Balancer"]
    R53["Amazon Route 53 DNS"]
    EC2["Spot / On-Demand EC2 Nodes"]
  end

  ESO -- "3. Fetches & Decrypts" --> SM
  LBC -. "Provisions from K8s Ingress" .-> ALB
  ExtDNS -. "Registers Hostname" .-> R53
  Karp -. "Autoscales in 30s" .-> EC2
```

---

## 2. The 4 Essential "AWS Glue" Controllers Inside EKS

When you move from on-premises Kubernetes to Amazon EKS, **Argo CD stays identical**, and you install **4 standard controllers** (each given least-privilege AWS permissions via **EKS Pod Identity**, Lab 05):

### 1. External Secrets Operator (`ESO`) — Replaces Vault Agent / SealedSecrets
- **Problem:** You can never commit raw Kubernetes `Secret` YAMLs into Git, yet Argo CD needs everything declarative in Git!
- **How ESO works:** You commit a safe **`ExternalSecret`** YAML into Git (which only contains the *name* of the AWS secret, e.g., `aws-lab-sandbox/gitops/app-runtime`, never the value!). Argo CD syncs that `ExternalSecret` into Kubernetes, and **ESO** calls AWS Secrets Manager / SSM, decrypts it via KMS, and creates the native Kubernetes `Secret` automatically!

### 2. AWS Load Balancer Controller (`LBC`) — Replaces MetalLB + NGINX/HAProxy
- **How it works:** Watches Kubernetes `Ingress` (and `Service type: LoadBalancer`) objects. When Argo CD syncs an `Ingress` annotated with `kubernetes.io/ingress.class: alb`, LBC calls AWS APIs to provision a real Layer-7 **Application Load Balancer** in your Public Edge Subnets (Lab 07) and routes traffic directly to Pod IPs (`target-type: ip`)!

### 3. ExternalDNS — Replaces Manual Bind / Infoblox Entries
- **How it works:** Reads `host: app.example.com` from your Kubernetes `Ingress` and automatically creates/updates the `A` Alias record in **Amazon Route 53** pointing to your ALB!

### 4. Karpenter — Replaces Static VMware Worker Nodes / Cluster Autoscaler
- **How it works:** Created by AWS for Kubernetes. When Argo CD deploys new pods that are `Pending` due to CPU/RAM, Karpenter bypasses slow EC2 Auto Scaling Groups and launches the exact right-sized EC2 Spot/On-Demand instance directly in ~30 seconds, then consolidates underutilized nodes automatically to cut AWS bills by 40–70%.
