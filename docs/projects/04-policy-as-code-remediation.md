# Project 04 Notebook: Policy-as-Code & Auto-Remediation

> **Lab Code:** `labs/04-policy-as-code-remediation` *(Planned)*

In Kubernetes you use **Kyverno** or **OPA Gatekeeper** to detect and mutate/block non-compliant resources. This guide explains the AWS-native equivalents.

---

## Services & Terms Explained

### 1. Amazon EventBridge
- **What it is:** AWS's serverless event bus. Every AWS API call (e.g., `PutBucketPublicAccessBlock`, `AuthorizeSecurityGroupIngress`) emits an event that EventBridge rules can match in real time.
- **GCP / Azure Equivalent:** Eventarc / Azure Event Grid.

### 2. AWS Lambda
- **What it is:** Serverless functions (Python, Go, Node.js) that run on demand with zero servers to patch. (1M requests/month free forever in real AWS; 100% free in LocalStack.)
- **Role in Auto-Remediation:** When EventBridge spots a misconfiguration (e.g., someone opens port `22` to `0.0.0.0/0` on a Security Group or disables S3 Public Access Block), it triggers a Lambda function that **automatically reverts the change** and logs an alert.

### 3. AWS Config
- **What it is:** Continuous configuration recorder and compliance engine that tracks resource state history and evaluates **Config Rules** (e.g., `s3-bucket-public-read-prohibited`, `encrypted-volumes`).
- **K8s / Azure Equivalent:** Kyverno Background Reports / Azure Policy.
- **Cost Note:** AWS Config charges per configuration item recorded in real AWS (~$0.003/item), so in our zero-cost lab we implement the **EventBridge + Lambda auto-remediation** pattern locally in LocalStack and document AWS Config Rules as reference.
