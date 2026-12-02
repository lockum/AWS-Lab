# Project 03 Notebook: Keyless CI/CD with GitHub Actions OIDC

> **Lab Code:** `labs/03-keyless-cicd-oidc` *(Planned)*

This guide explains how **keyless CI/CD authentication** works between GitHub Actions and AWS — eliminating static keys and passwords forever.

---

## Services & Terms Explained

### 1. OIDC (OpenID Connect) Identity Provider in AWS IAM
- **What it is:** A trust bridge registered inside AWS IAM pointing to GitHub's OIDC issuer (`https://token.actions.githubusercontent.com`). It tells AWS: *"Trust cryptographic JWTs signed by GitHub Actions."*
- **GCP / Azure Equivalent:** GCP Workload Identity Federation / Azure AD Federated Identity Credentials.

### 2. How the Keyless OIDC Handshake Works
1. Your GitHub Actions job declares `permissions: id-token: write`.
2. GitHub mints a short-lived, signed **OIDC JWT** containing claims like:
   - `sub`: `repo:lockum/AWS-Lab:ref:refs/heads/main` (exact repo + branch!)
   - `aud`: `sts.amazonaws.com`
3. `aws-actions/configure-aws-credentials` sends that JWT to **AWS STS (`AssumeRoleWithWebIdentity`)**.
4. AWS verifies the signature against GitHub's public keys and checks the **IAM Role Trust Policy** (`sub` must match your exact repo/branch).
5. STS returns temporary credentials valid only for that single pipeline run (e.g., 15–60 minutes). **Zero secrets stored in GitHub!**

### 3. Trust Policy vs. Identity Policy (Critical AWS Distinction)
- **Trust Policy (Resource-based policy on the IAM Role):** Answers *"WHO is allowed to assume this role?"* (e.g., ONLY `repo:lockum/AWS-Lab:ref:refs/heads/main`).
- **Identity Policy (Attached to the IAM Role):** Answers *"WHAT can this role do once assumed?"* (e.g., read S3 state, plan Terraform).
- **Gotcha:** If you use a wildcard like `repo:lockum/*` or forget the `sub` condition in your Trust Policy, **any GitHub repository on the internet** could assume your AWS role! Always pin `repo:<org>/<repo>:ref:refs/heads/<branch>` or `environment:<env>`.
