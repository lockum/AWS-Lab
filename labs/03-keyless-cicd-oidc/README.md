# Lab 03: Keyless CI/CD with GitHub Actions OIDC Federation

> **New to these AWS terms?** Read the **[Project 03 Study Guide ("What Is What")](../../docs/projects/03-keyless-cicd-oidc.md)** first for plain-English explanations of OIDC Identity Providers, JWT `sub`/`aud` claims, STS `AssumeRoleWithWebIdentity`, and Trust Policy vs. Identity Policy.

This lab eliminates static AWS keys (`AKIA...`) and passwords from CI/CD forever using **GitHub Actions OIDC Federation** + **Role Separation (Plan vs. Apply)** + **Encrypted Remote Terraform State**:
- **IAM OIDC Identity Provider**: Trusts cryptographic JWTs minted by `https://token.actions.githubusercontent.com`.
- **Two Separated CI/CD Roles (GitOps Least Privilege)**:
  - **`github-oidc-plan` (Read-Only)**: Allowed for Pull Requests and `main` on `lockum/AWS-Lab` only. Cannot modify infrastructure or state.
  - **`github-oidc-apply` (Deploy Role)**: Strictly locked to `ref:refs/heads/main` and the protected `production` GitHub Environment. **Untrusted Pull Requests can never assume this role.**
- **CI/CD IAM Permission Boundary**: Hard guardrail ceiling on both roles blocking out-of-region deploys, static key creation (`iam:CreateAccessKey`), boundary tampering, and `organizations:*`.
- **Hardened Terraform Remote State S3 Bucket**: KMS-encrypted (CMK with auto-rotation), versioned, Public Access Blocked, TLS-only, and ready for Terraform >= 1.10 native S3 lockfiles (`use_lockfile = true`).

---

## Keyless OIDC Handshake Flow

```mermaid
sequenceDiagram
  participant GHA as GitHub Actions Runner
  participant OIDC as GitHub OIDC Issuer
  participant STS as AWS STS
  participant IAM as IAM Role Trust Policy
  participant S3 as Encrypted TF State S3

  GHA->>OIDC: Request OIDC JWT (permissions: id-token: write)
  OIDC-->>GHA: Signed JWT (sub: repo:lockum/AWS-Lab:ref:refs/heads/main, aud: sts.amazonaws.com)
  GHA->>STS: AssumeRoleWithWebIdentity(RoleArn, JWT)
  STS->>IAM: Verify JWT signature + exact aud & sub claim
  IAM-->>STS: Match! Apply Permission Boundary ceiling
  STS-->>GHA: Short-lived STS Token (valid 1 hour, zero stored secrets)
  GHA->>S3: terraform plan / apply over TLS + KMS
```

---

## On-Prem / GCP / Azure DevOps Mapping

| AWS Resource in This Lab | On-Prem / GitLab CI Equivalent | GCP Equivalent | Azure DevOps / Entra ID |
|---|---|---|---|
| `aws_iam_openid_connect_provider` | Vault JWT Auth Backend (`id_tokens`) | Workload Identity Pool & Provider | Federated Identity Credential |
| `sts:AssumeRoleWithWebIdentity` | Vault JWT Login → Dynamic Lease | STS Token Exchange + SA Impersonation | OIDC Token Exchange → Managed Identity |
| `github-oidc-plan` vs `apply` Roles | Protected Branch Vault Roles | Separate PR vs. Prod Service Accounts | Separate Pipeline Service Connections |
| S3 Remote State + `.tflock` | GitLab Managed Terraform State | GCS Remote State Bucket | Azure Storage Blob Backend |

---

## How to Run (100% Free via LocalStack)

```bash
cd labs/03-keyless-cicd-oidc
make init
make validate
make scan
make apply
make verify
```

### Connecting to Real AWS Later (Zero Secrets in GitHub!)
When you deploy this module to a real AWS account (`terraform apply -var="use_localstack=false"`):
1. Copy the `plan_role_arn` output.
2. In GitHub: **Settings → Secrets and variables → Actions → Variables** (not Secrets — a Role ARN is not a secret!), add:
   - `AWS_OIDC_ROLE_ARN` = `<plan_role_arn>`
   - `AWS_REGION` = `eu-central-1`
3. Trigger [`.github/workflows/terraform-security.yml`](../../.github/workflows/terraform-security.yml) via **Run workflow** with `run_aws_oidc_plan = true` — GitHub Actions will authenticate to AWS with zero stored keys!

### Tear Down
```bash
make destroy
```

---

## Interview Talking Points (Senior Platform / DevSecOps)
- **What is the #1 GitHub OIDC misconfiguration?** Putting a wildcard like `repo:my-org/*` (or omitting the `sub` condition) in the IAM Trust Policy. If `sub` is missing, **any GitHub repository on earth** can assume your AWS role! Always pin `StringEquals` on both `aud = sts.amazonaws.com` and exact `sub` claims (`repo:<org>/<repo>:ref:refs/heads/main` or `environment:production`).
- **Why split `plan` and `apply` into two IAM roles?** Pull Requests run untrusted code changes. By giving PRs a read-only `plan` role and restricting the write-capable `apply` role strictly to protected `main` / manual-approval `production` environments, a malicious PR can never modify cloud infrastructure.
- **Why no DynamoDB table for Terraform state locking?** Starting in Terraform `1.10+`, the S3 backend supports native S3 conditional writes (`use_lockfile = true`), eliminating the extra DynamoDB table while keeping strong state locking.
