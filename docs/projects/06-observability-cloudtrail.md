# Project 06 Notebook: Audit Logging & Threat Detection

> **Lab Code:** [`labs/06-observability-cloudtrail`](../../labs/06-observability-cloudtrail/)

This guide covers how AWS records *who did what* and detects threats across your account.

---

## Services & Terms Explained

### 1. AWS CloudTrail
- **What it is:** The immutable **audit log of every API call** made in your AWS account (Console clicks, AWS CLI, Terraform, STS `AssumeRole`, SDK calls).
- **On-Prem / GCP / Azure Equivalent:** Kubernetes API Audit Logs / GCP Cloud Audit Logs / Azure Activity Log.
- **Hardening Best Practices:**
  - Enable a **Multi-Region Trail** with **Log File Validation** (`enable_log_file_validation = true` — cryptographic SHA-256 digest prevents tampering).
  - Deliver logs to a hardened S3 bucket encrypted with a **KMS CMK**.

### 2. Amazon CloudWatch (Logs, Metrics & Alarms)
- **What it is:** AWS's native observability platform for application/infrastructure logs (CloudWatch Logs), time-series metrics (CloudWatch Metrics), and alerting (CloudWatch Alarms).
- **On-Prem / GCP Equivalent:** Loki + Prometheus + Alertmanager / GCP Cloud Logging & Monitoring.

### 3. Amazon GuardDuty
- **What it is:** Managed threat detection service that continuously analyzes CloudTrail, VPC Flow Logs, DNS logs, and EKS Audit Logs using ML + threat intelligence (e.g., detects crypto-mining, leaked IAM credentials used from Tor, or unusual S3 exfiltration).
- **On-Prem Equivalent:** Falco + SIEM correlation rules.

### 4. AWS Security Hub
- **What it is:** Single-pane-of-glass security posture dashboard that aggregates findings from GuardDuty, AWS Config, Inspector, and Trivy/third-party scanners, and scores your account against **CIS AWS Foundations Benchmark** and **FSBP**.
