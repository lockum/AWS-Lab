# Project 04 Notebook: Policy-as-Code & Auto-Remediation

> **Lab Code:** [`labs/04-policy-as-code-remediation`](../../labs/04-policy-as-code-remediation/)

In Kubernetes you use **Kyverno** or **OPA Gatekeeper** to detect and mutate/block non-compliant resources. This guide explains the AWS-native **Shift-Right** equivalents used in **Project 04**.

---

## Mental Model: Shift-Left vs. Shift-Right

- **Shift-Left (Before Deployment — Labs 01–03):** `trivy config` and `tflint` in GitHub Actions catch bad Terraform code *before* it merges.
- **Shift-Right (After Deployment — Lab 04):** What if an admin logs into the AWS Web Console during an incident and turns off `PublicAccessBlock` on an S3 bucket? Git never saw that click! **EventBridge + Lambda** watches live AWS API events and **reverts the misconfiguration within seconds**.

---

## Services & Terms Explained

### 1. Amazon EventBridge
- **What it is:** AWS's serverless event bus. Every AWS API call recorded by CloudTrail emits a JSON event that **EventBridge Rules** can filter using an `event_pattern` (e.g., matching `DeleteBucketPublicAccessBlock` or `PutBucketPublicAccessBlock`).
- **On-Prem / GCP / Azure Equivalent:** Kubernetes API Watch / GCP Eventarc / Azure Event Grid.

### 2. AWS Lambda
- **What it is:** Serverless compute that runs your Python/Go/Node.js function only when triggered — zero servers to manage, and **1 million invocations/month are free forever** in real AWS (100% free in LocalStack).
- **X-Ray Active Tracing (`tracing_config = Active`):** Distributed tracing for serverless calls so you can see exact latency and errors across EventBridge → Lambda → S3 → SNS.

### 3. Amazon SNS (Simple Notification Service)
- **What it is:** Serverless pub/sub fan-out messaging topic. One security alert published to an **SNS Topic** can fan out simultaneously to Slack/Teams webhooks, PagerDuty, email, or SIEM queues.
- **On-Prem / GCP Equivalent:** Alertmanager / Cloud Pub/Sub.

### 4. Amazon SQS (Simple Queue Service) & Dead-Letter Queue (DLQ)
- **What it is:** Managed message queue. When attached to Lambda as a **Dead-Letter Queue (`dead_letter_config`)**, any failed asynchronous security event is saved for **14 days** instead of vanishing — critical for production High Availability and security forensics!

### 5. AWS Config (Enterprise Reference)
- **What it is:** Continuous configuration recorder that evaluates **AWS Config Rules** (e.g., `s3-bucket-public-read-prohibited`).
- **Cost Nuance:** AWS Config charges ~$0.003 per configuration item recorded in real AWS, whereas **EventBridge + Lambda** costs virtually **$0** and reacts in sub-second real time.
