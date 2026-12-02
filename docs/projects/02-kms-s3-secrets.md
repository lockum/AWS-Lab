# Project 02 Notebook: Encryption, Hardened Storage & Secrets

> **Lab Code:** `labs/02-kms-s3-secrets` *(Planned)*

This guide explains the AWS encryption, storage, and secrets services used in **Project 02**.

---

## Services & Terms Explained

### 1. AWS KMS — Envelope Encryption
- **What it is:** KMS never encrypts giant files directly over the network. Instead, KMS generates a **Data Key** (plaintext + encrypted copy). Your app/service encrypts the data locally with the plaintext Data Key, throws the plaintext key away, and stores the encrypted Data Key alongside the ciphertext.
- **CMK vs. AWS Managed Key:**
  - **AWS Managed Key (`aws/s3`):** Created automatically by AWS; you cannot customize its Key Policy or share it cross-account.
  - **Customer Managed Key (CMK):** You control the Key Policy, audit usage in CloudTrail, enable annual rotation, and revoke access instantly.

### 2. Amazon S3 (Simple Storage Service)
- **What it is:** Object storage (buckets + objects). Bucket names are **globally unique** across all AWS accounts.
- **GCP / Azure Equivalent:** Google Cloud Storage (GCS) / Azure Blob Storage.
- **Mandatory Hardening Controls (Always enforce all 5):**
  1. **Block Public Access:** All 4 flags (`block_public_acls`, `block_public_policy`, `ignore_public_acls`, `restrict_public_buckets`) set to `true`.
  2. **SSE-KMS Encryption:** Encrypt every object using a KMS CMK + Bucket Key (reduces KMS API calls/cost by ~99%).
  3. **Versioning:** Protects against accidental deletion or ransomware overwrites.
  4. **Enforce TLS (`aws:SecureTransport`):** Bucket Policy explicitly denies any `http://` (non-HTTPS) request.
  5. **Access Logging / Lifecycle Rules:** Audit access and expire old object versions automatically.

### 3. AWS Secrets Manager vs. SSM Parameter Store
- **AWS Secrets Manager:** Full secrets vault with built-in **automatic rotation** (via Lambda) for RDS, Redshift, and custom secrets. (~$0.40/secret/month in real AWS; free in LocalStack.)
- **AWS Systems Manager (SSM) Parameter Store:** Hierarchical key-value store (`/platform/prod/db_url`) supporting KMS-encrypted `SecureString` parameters. **Standard tier is 100% FREE** in real AWS (no built-in auto-rotation).
  - *Real AWS Gotcha:* SSM **forbids** parameter names starting with `/aws` or `/ssm` (case-insensitive) because AWS reserves those prefixes for AWS-managed public parameters. Always namespace under `/platform/...` or `/app/...`.
- **On-Prem / GCP / Azure Equivalent:** HashiCorp Vault / GCP Secret Manager / Azure Key Vault.
