# Lab 06: Audit Logging, CIS Security Alarms & Threat Detection (SIEM Foundation)

> **New to these AWS terms?** Read the **[Project 06 Study Guide ("What Is What")](../../docs/projects/06-observability-cloudtrail.md)** first for plain-English explanations of CloudTrail, CloudWatch Logs/Alarms, GuardDuty, and Security Hub.

This lab completes your **6-Layer Enterprise AWS DevSecOps Landing Zone** by adding **immutable audit logging, CIS Benchmark real-time alerting, and read-only SOC forensics** (your **Kubernetes Audit Logs + Falco + Loki + Prometheus Alertmanager** equivalent on AWS):

1. **Immutable Audit Archive S3 Bucket (`cloudtrail-archive`):**
   - 5-point hardened, KMS CMK encrypted, versioned, TLS-only, with a least-privilege CloudTrail delivery policy locked via `aws:SourceAccount` (prevents Confused Deputy log-injection attacks).
2. **KMS-Encrypted CloudWatch Audit Log Group + CIS Benchmark Alarms (100% Live in LocalStack!):**
   - **CIS 4.3 — Root Account Usage Filter & Alarm (`threshold = 1`):** Fires an immediate `CRITICAL` alert to an encrypted **SOC SNS Topic** the moment anyone touches the AWS Root account.
   - **CIS 4.1 — Unauthorized API Calls Filter & Alarm (`threshold = 5`):** Detects spikes in `AccessDenied` / `UnauthorizedOperation` (reconnaissance or IAM privilege probing).
3. **Separation of Duties — Read-Only SOC Auditor Role (`soc-auditor-readonly`):**
   - Lets security analysts investigate logs and alarms (`logs:FilterLogEvents`, `cloudwatch:DescribeAlarms`) with **zero permission to delete or tamper with audit evidence**.
4. **Real-AWS SIEM Blueprint (`siem_blueprint.tf` — Scanned by Trivy!):**
   - **Multi-Region CloudTrail** (`is_multi_region_trail = true`, `enable_log_file_validation = true` SHA-256 tamper-proof digest — **1st Trail is FREE forever in real AWS!**), plus optional **Amazon GuardDuty** and **AWS Security Hub**.

---

## Architecture & CIS Alarm Pipeline

```mermaid
flowchart LR
  API["Every AWS API Call<br/>(CLI, Console, STS, OIDC)"] --> CT["Multi-Region CloudTrail<br/>(SHA-256 Digest Validation)"]
  CT -- "Long-Term Archive" --> S3["5-Point Hardened S3<br/>(KMS CMK + Versioning)"]
  CT -- "Real-Time Stream" --> CW["CloudWatch Log Group<br/>(KMS CMK Encrypted)"]
  CW --> F1["CIS 4.3 Filter:<br/>Root Account Used"]
  CW --> F2["CIS 4.1 Filter:<br/>AccessDenied Spike"]
  F1 --> A1["CloudWatch Alarm"]
  F2 --> A2["CloudWatch Alarm"]
  A1 --> SNS["Encrypted SOC SNS Topic<br/>(PagerDuty / Slack / SIEM)"]
  A2 --> SNS
  SOC["SOC Auditor Role<br/>(Read-Only Forensics)"] -. "Investigates (Cannot Delete)" .-> CW
```

---

## On-Prem / Kubernetes / GCP / Azure Mapping

| AWS Resource in This Lab | On-Prem / K8s Equivalent | GCP Equivalent | Azure Equivalent |
|---|---|---|---|
| `aws_cloudtrail` (Multi-Region + SHA-256) | K8s `kube-apiserver` Audit Policy + WORM | GCP Cloud Audit Logs | Azure Activity Log |
| `aws_cloudwatch_log_metric_filter` | Loki LogQL Recording Rules | Log-Based Metrics | Log Analytics KQL Alerts |
| `aws_cloudwatch_metric_alarm` | Prometheus Alertmanager Rules | Cloud Monitoring Alerting | Azure Monitor Alerts |
| `aws_guardduty_detector` | Falco + Threat Intel Feeds | Security Command Center (Threat) | Microsoft Defender for Cloud |
| `aws_securityhub_account` | Kubescape / Trivy Operator Dashboard | Security Command Center (Posture) | Defender CSPM (CIS Score) |

---

## How to Run & Simulate a Root Intrusion Alarm (100% Free via LocalStack)

> **Important:** Because we updated `docker-compose.yml` to unlock `cloudwatch` (and `route53` for future networking labs), restart LocalStack once from the repo root (`make -C ../.. down && make -C ../.. up`).

```bash
cd labs/06-observability-cloudtrail
make init
make validate
make scan      # Scans BOTH LocalStack resources AND real-AWS CloudTrail/GuardDuty/SecurityHub!
make apply
make verify

# Simulate an AWS Root ConsoleLogin and trigger the CIS 4.3 Critical Alarm!
make test-alarm
```

### Tear Down
```bash
make destroy
```

---

## Interview Talking Points (Senior Platform / SecOps)
- **Why must CloudTrail ALWAYS be `is_multi_region_trail = true`?** Attackers who compromise credentials intentionally spin up crypto-mining GPUs in obscure regions your company doesn't use (e.g., `ap-east-1` or `sa-east-1`). A single-region trail in `eu-central-1` would be completely blind to that attack!
- **What does `enable_log_file_validation = true` actually do?** Every hour, CloudTrail writes a signed **SHA-256 digest file** chaining each log file to the previous one. Even if an attacker somehow modified or deleted a log file in S3, `aws cloudtrail validate-logs` cryptographically proves the exact time window that was tampered with.
- **Why separate the SOC Auditor Role (`soc-auditor-readonly`)?** Compliance standards (SOC 2, ISO 27001, PCI-DSS) require that neither developers nor security analysts can delete or alter audit trails (`logs:DeleteLogGroup` and `s3:DeleteObject` omitted).
