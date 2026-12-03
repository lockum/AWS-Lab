# Lab 04: Real-Time Policy-as-Code & Auto-Remediation (AWS Kyverno Equivalent)

> **New to these AWS terms?** Read the **[Project 04 Study Guide ("What Is What")](../../docs/projects/04-policy-as-code-remediation.md)** first for plain-English explanations of EventBridge, Lambda, Dead-Letter Queues, and AWS Config.

In Kubernetes, **Kyverno** watches the API server and automatically mutates or blocks non-compliant resources. In AWS, we build **shift-right continuous compliance** using **Amazon EventBridge + AWS Lambda + SNS + SQS DLQ**:
- **Drift Scenario**: A rogue admin or broken script weakens `PublicAccessBlock` on a production S3 bucket (`False`).
- **EventBridge Rule**: Detects `DeleteBucketPublicAccessBlock`, `PutBucketPublicAccessBlock`, or `PutBucketAcl` events in real time.
- **Python 3.12 Auto-Remediator Lambda**: Immediately restores all 4 `PublicAccessBlock` flags back to `True` and publishes a structured JSON security incident to a KMS-encrypted **SNS Topic**.
- **Production HA Resilience**: Configured with an encrypted **SQS Dead-Letter Queue (DLQ)** (14-day retention so failed remediations are never lost) and **AWS X-Ray Active Tracing**.
- **Zero Data-Plane Blast Radius**: Lambda's IAM Role + Permission Boundary explicitly **denies** `s3:GetObject`, `s3:PutObject`, `s3:DeleteObject`, and `iam:*` — the remediator can fix bucket guardrails without ever reading confidential files!

---

## Architecture & Auto-Remediation Loop

```mermaid
flowchart LR
  Rogue["Rogue Admin / Drift<br/>(Sets PublicAccessBlock = False)"] --> S3["Monitored S3 Bucket"]
  S3 -- "API Event" --> EB["Amazon EventBridge Rule<br/>(s3-public-drift-rule)"]
  EB -- "Triggers" --> fn["Python 3.12 Lambda<br/>(s3-public-remediator)<br/>X-Ray Active"]
  fn -- "1. Restores All 4 Flags = True" --> S3
  fn -- "2. Publishes Incident JSON" --> SNS["Encrypted SNS Topic<br/>(Security Alerts)"]
  fn -. "On Failure (HA)" .-> DLQ["Encrypted SQS DLQ<br/>(14-Day Forensics)"]
  KMS["Dedicated KMS CMK<br/>(Auto-Rotation)"] -.encrypts.-> SNS
  KMS -.encrypts.-> DLQ
  KMS -.encrypts.-> S3
```

---

## On-Prem / Kubernetes / GCP / Azure Mapping

| AWS Resource in This Lab | On-Prem / K8s Equivalent | GCP Equivalent | Azure Equivalent |
|---|---|---|---|
| `aws_cloudwatch_event_rule` (EventBridge) | K8s Admission / Informer Watch | Eventarc Trigger (Audit Logs) | Azure Event Grid |
| `aws_lambda_function` (Auto-Remediator) | Kyverno Mutate / ClusterPolicy | Cloud Run Functions Remediator | Azure Policy `DeployIfNotExists` / Functions |
| `aws_sns_topic` (Security Alerts) | Alertmanager Webhook / PagerDuty | Cloud Pub/Sub Notification | Azure Action Groups |
| `aws_sqs_queue` (Dead-Letter Queue) | Kafka / RabbitMQ DLQ | Pub/Sub Dead-Letter Topic | Service Bus / Storage DLQ |

---

## How to Run & Simulate Live Drift (100% Free via LocalStack)

```bash
cd labs/04-policy-as-code-remediation
make init
make validate
make scan
make apply
make verify

# Run the live attack & auto-remediation simulation!
make test-drift
```

Look at what `make test-drift` does end-to-end:
1. Weakens all 4 `PublicAccessBlock` flags on `aws-lab-sandbox-monitored-assets-000000000000` to **`False`**.
2. Prints the broken (`False`) bucket state.
3. Fires the EventBridge drift event → triggers the Python Lambda inside Docker → restores all 4 flags back to **`True`** automatically!

### Tear Down
```bash
make destroy
```

---

## Interview Talking Points (Senior Platform / DevSecOps)
- **Shift-Left vs. Shift-Right Security:** Trivy + TFLint in GitHub Actions (**Shift-Left**, Labs 01–03) block bad Terraform before merge, *but they cannot stop someone clicking in the AWS Console at 2 AM*. EventBridge + Lambda (**Shift-Right**, Lab 04) closes that gap in seconds by reverting out-of-band console drift automatically.
- **Why EventBridge + Lambda instead of AWS Config in small/cost-sensitive accounts?** AWS Config charges per configuration item change (~$0.003 each, which can snowball in ephemeral K8s/ASG environments), whereas EventBridge rules matching CloudTrail management events + Lambda (1M free requests/mo) cost virtually **$0** and react in sub-second real time.
- **Why attach an SQS Dead-Letter Queue (DLQ) to a security Lambda?** If an asynchronous EventBridge-invoked Lambda fails (e.g., throttling or transient error), AWS retries twice and drops the event. A KMS-encrypted DLQ preserves the failed security event for 14 days so SecOps never loses visibility.
