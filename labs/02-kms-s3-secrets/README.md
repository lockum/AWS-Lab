# Lab 02: KMS Envelope Encryption, 5-Point Hardened S3 & Secrets Management

> **New to these AWS terms?** Read the **[Project 02 Study Guide ("What Is What")](../../docs/projects/02-kms-s3-secrets.md)** first for plain-English explanations of KMS Envelope Encryption, CMK vs. AWS Managed Keys, S3 hardening, and Secrets Manager vs. SSM Parameter Store.

This lab builds the **data protection and secrets layer** (your **HashiCorp Vault / GCP Cloud KMS + GCS + Secret Manager** equivalent on AWS):
- **Separation of Duties with Two KMS CMKs** — one CMK for S3 storage, one CMK for Secrets/SSM, both with **automatic annual key rotation** (`enable_key_rotation = true`) and `kms:ViaService` conditions.
- **5-Point Hardened S3 Bucket** + dedicated **S3 Server Access Logs Bucket** — Block Public Access, SSE-KMS with S3 Bucket Keys, Versioning, TLS-only & KMS-only Bucket Policy, and Lifecycle cleanup.
- **AWS Secrets Manager** — KMS-encrypted secret vault for rotatable credentials (demo placeholder injected *only* in LocalStack; never commit real secrets to Git).
- **AWS SSM Parameter Store (`SecureString`)** — 100% free in real AWS for encrypted application config.
- **Keyless Least-Privilege Reader Role** — scoped strictly to this lab's exact bucket, secret ARN, SSM prefix, and `kms:Decrypt` via approved AWS services.

---

## Architecture

```mermaid
flowchart TB
  subgraph IAM["Keyless Identity"]
    Role["App Reader IAM Role<br/>(STS AssumeRole, Least Privilege)"]
  end

  subgraph KMS["KMS Customer Managed Keys (Auto-Rotation)"]
    KMS_S3["Storage CMK<br/>(kms:ViaService = s3)"]
    KMS_SEC["Secrets CMK<br/>(kms:ViaService = secretsmanager, ssm)"]
  end

  subgraph Storage["Hardened S3 Storage"]
    Data["Secure Data Bucket<br/>(Public Blocked, Versioning,<br/>SSE-KMS + Bucket Key, TLS-only)"]
    Logs["Access Logs Bucket<br/>(KMS-Encrypted, Lifecycle)"]
    Data -- "Server Access Logs" --> Logs
  end

  subgraph Secrets["Secrets & Config (Vault Equivalent)"]
    SM["Secrets Manager<br/>(Rotatable DB Credentials)"]
    SSM["SSM Parameter Store<br/>(Free SecureString Config)"]
  end

  Role -- "Read Over TLS" --> Data
  Role -- "GetSecretValue" --> SM
  Role -- "GetParameter" --> SSM
  KMS_S3 -.encrypts.-> Data
  KMS_S3 -.encrypts.-> Logs
  KMS_SEC -.encrypts.-> SM
  KMS_SEC -.encrypts.-> SSM
```

---

## On-Prem / Kubernetes / GCP / Azure Mapping

| AWS Resource in This Lab | On-Prem / K8s Equivalent | GCP Equivalent | Azure Equivalent |
|---|---|---|---|
| `aws_kms_key` (CMK + Auto-Rotation) | HashiCorp Vault Transit / HSM | Cloud KMS (CMEK) | Azure Key Vault Keys |
| `aws_s3_bucket` (5-point hardened) | MinIO / Ceph RGW + TLS + KMS | GCS Bucket (UBLA + CMEK) | Azure Storage Account (Private + CMK) |
| `aws_secretsmanager_secret` | HashiCorp Vault Dynamic Secrets | GCP Secret Manager | Azure Key Vault Secrets |
| `aws_ssm_parameter` (`SecureString`) | SealedSecrets / Vault KV v2 | Secret Manager / Config | Azure App Configuration |
| `kms:ViaService` IAM Condition | Vault Policy + AppRole scoping | IAM Conditions | Key Vault Access Policies / RBAC |

---

## How to Run (100% Free via LocalStack)

> **Important:** Because we added `ssm` to `docker-compose.yml`, restart LocalStack once from the repo root (`make down && make up`) if it was started earlier.

```bash
cd labs/02-kms-s3-secrets
make init
make validate
make scan
make apply
make verify
```

### Empirical Security Test: Try Uploading to S3 With vs. Without KMS
```bash
# Upload an object using KMS encryption (succeeds)
echo "confidential-payload" > /tmp/test.txt
AWS_PAGER="" AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=eu-central-1 \
  aws --endpoint-url=http://localhost:4566 s3api put-object \
  --bucket aws-lab-sandbox-secure-data-000000000000 \
  --key test.txt \
  --body /tmp/test.txt \
  --server-side-encryption aws:kms
rm -f /tmp/test.txt
```

### Tear Down
```bash
make destroy
```

---

## Interview Talking Points (Senior Platform / DevSecOps)
- **Why two separate KMS CMKs?** Separation of duties & blast-radius isolation: compromising a storage-read role cannot decrypt database secrets, and `kms:ViaService` ensures the Storage CMK can *only* be called through the S3 service endpoint (not arbitrary `kms:Decrypt` CLI calls).
- **Why enable S3 Bucket Keys (`bucket_key_enabled = true`)?** Without S3 Bucket Keys, every single S3 `PUT`/`GET` triggers a billable KMS API call ($0.03 per 10,000 requests). S3 Bucket Keys generate a short-lived bucket-level key from KMS, cutting KMS costs and latency by up to **99%**.
- **Secrets Manager vs. SSM Parameter Store?** Use **SSM Parameter Store (`SecureString`, Standard tier)** for free encrypted app config and non-rotating tokens; use **Secrets Manager** when you need automated secret rotation (e.g., RDS/Aurora credentials), cross-account sharing, or multi-region replication.
