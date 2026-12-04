# Lab 11: Visual Kubernetes GitOps Lab (`GitHub -> Argo CD -> K8s + AWS Secrets Manager`)

> **Complete Architecture, Networking & DevSecOps Deep-Dive:** Read **[Project 11 Notebook](../../docs/projects/11-eks-gitops-argocd-eso.md)** for the full visual schema covering every deployed component, North-South/East-West packet flows, Local Docker Bridge vs. Real AWS PrivateLink networking, and the 6-stage DevSecOps lifecycle.

This is a **100% visible, interactive browser lab** running locally for **$0** (`kind` Kubernetes + real **Argo CD** + real **External Secrets Operator** + **LocalStack AWS Secrets Manager**):

1. **Argo CD Visual Topology UI (`https://localhost:8080`):**
   - Watches [`labs/11-eks-gitops-argocd-eso/gitops-app`](./gitops-app/) directly in your **`https://github.com/lockum/AWS-Lab.git`** repository!
2. **External Secrets Operator (`ESO`) Live AWS Bridge:**
   - Argo CD syncs [`external-secret.yaml`](./gitops-app/external-secret.yaml) (which contains **zero secret values in Git**).
   - ESO reaches out from Kubernetes into **LocalStack AWS Secrets Manager**, decrypts `aws-lab-sandbox/gitops/app-runtime` (encrypted by your KMS CMK), and creates the native Kubernetes `Secret` (`aws-runtime-secret`) automatically!
3. **Live Dark-Mode App Dashboard (`http://localhost:8090`):**
   - Renders a visual web dashboard inside two hardened non-root Kubernetes Pods displaying:
     - **Live Pod Runtime** (`Pod Name`, `Namespace`, `Pod IP`, `UID 101 ReadOnlyFS`)
     - **Argo CD GitOps ConfigMap** (`APP_BANNER`, `GITOPS_ENVIRONMENT`)
     - **Decrypted AWS Secrets Manager Payload** delivered via ESO!

---

## Step-by-Step: Run & Open Both Visual Dashboards

### 1. Install `kind` & `helm` (One-Time on Mac)
```bash
brew install kind helm
```

### 2. Push Lab 11 to GitHub (So Argo CD Can Pull It From Your Repo!)
```bash
cd /Users/tarikozluk/AWS-Lab
git add .
git commit -m "feat(lab-11): add visual Argo CD + External Secrets Operator GitOps lab"
git push
```

### 3. Provision AWS Secrets in LocalStack & Boot Kubernetes + Argo CD + ESO
```bash
# Make sure LocalStack is running (`make -C /Users/tarikozluk/AWS-Lab up`)
cd /Users/tarikozluk/AWS-Lab/labs/11-eks-gitops-argocd-eso
make init
make scan
make apply        # Creates KMS CMK + Secrets Manager secret in LocalStack
make cluster-up   # Creates kind K8s, bridges LocalStack, installs ESO & Argo CD
make gitops-sync  # Registers Argo CD Application -> pulls from your GitHub repo!
make verify
```

### 4. Open Both Visual UIs in Your Browser!
Open **two terminal tabs** inside `labs/11-eks-gitops-argocd-eso`:

- **Tab 1 — Argo CD Visual Graph (`https://localhost:8080`):**
  ```bash
  make open-argocd
  ```
  *(Log in with `admin` and the printed password — click the `aws-lab-gitops-dashboard` tile to see the live Kubernetes + ExternalSecret resource graph!)*

- **Tab 2 — Deployed App Web Dashboard (`http://localhost:8090`):**
  ```bash
  make open-app
  ```
  *(Open `http://localhost:8090` to see the live app displaying your Pod IP, GitOps ConfigMap, and decrypted LocalStack AWS Secret!)*

---

## Try a Live GitOps Experiment!
1. Edit `APP_BANNER` in [`gitops-app/configmap.yaml`](./gitops-app/configmap.yaml), `git commit` & `git push`.
2. In **Argo CD UI (`https://localhost:8080`)**, click **Refresh** → **Sync** (and restart/rollout or bump pod annotation) — watch Argo CD reconcile your cluster live!

### Clean Up When Done (Frees RAM)
```bash
make cluster-down
```

---

## Architectural Takeaways & Production Knowledge
- **Pull-Based GitOps Security:** Notice GitHub Actions **never** needed `kubeconfig` or admin network access into your Kubernetes cluster! Even if your private EKS API server has `endpoint_public_access = false` (Lab 05), Argo CD runs *inside* the private VPC and pulls outbound from GitHub over HTTPS `443`.
- **Zero Secrets in Git:** Committing base64 `Secret` YAMLs to Git is equivalent to committing plaintext passwords. Pairing **Argo CD + External Secrets Operator + AWS Secrets Manager (via EKS Pod Identity)** keeps Git 100% secret-free while keeping deployment 100% declarative.
