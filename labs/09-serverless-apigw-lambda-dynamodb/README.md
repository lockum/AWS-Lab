# Lab 09: Serverless Microservice (API Gateway + Python Lambda + KMS DynamoDB)

> **Read First:** **[Project 09 Study Guide ("What Is What")](../../docs/projects/09-serverless-apigw-lambda-dynamodb.md)** — plain-English breakdown of API Gateway (`REST` vs. `HTTP`), DynamoDB On-Demand capacity & Point-in-Time Recovery, and why serverless prefers stateless DynamoDB over TCP database pools.

This lab deploys a **100% live, scale-to-zero Serverless REST API** in LocalStack:
- **Amazon API Gateway (`orders-api`):** Regional REST endpoint with **X-Ray Active Tracing** and **KMS-encrypted CloudWatch Access Logging**.
- **AWS Lambda (`orders-service`):** Python 3.12 handler (`POST /orders` & `GET /orders`) with **X-Ray Active Tracing** and a least-privilege IAM Role scoped strictly to one DynamoDB table.
- **Amazon DynamoDB (`aws-lab-sandbox-orders`):** `PAY_PER_REQUEST` (scales to $0 when idle), **KMS CMK encryption**, and **35-day Point-in-Time Recovery (`PITR`)**.

---

## Architecture

```mermaid
flowchart LR
  Client["HTTP Client<br/>(curl / Frontend)"] -- "POST / GET /orders" --> APIGW["Amazon API Gateway<br/>(X-Ray + KMS Access Logs)"]
  APIGW -- "AWS_PROXY" --> Lambda["Python 3.12 Lambda<br/>(X-Ray Active)"]
  Lambda -- "PutItem / Scan<br/>(Least-Privilege IAM)" --> DDB["Amazon DynamoDB<br/>(On-Demand + KMS CMK + PITR)"]
```

---

## How to Run & Test Live HTTP Traffic (100% Free via LocalStack)

```bash
cd labs/09-serverless-apigw-lambda-dynamodb
make init
make validate
make scan
make apply
make verify

# Send real HTTP POST & GET requests through API Gateway -> Lambda -> DynamoDB!
make test-api
```

---

## Architectural Takeaways & Production Knowledge
- **Why enable Point-in-Time Recovery (`PITR`) on every production DynamoDB table?** Unlike S3 Versioning, deleting an item or dropping a DynamoDB table without `PITR` is irreversible. `PITR` maintains continuous per-second incremental backups for 35 days with zero performance impact on reads/writes.
- **Why use `AWS_PROXY` integration between API Gateway and Lambda?** `AWS_PROXY` passes the raw HTTP method, headers, query parameters, and body straight into `event` without fragile Velocity Mapping Templates (VTL).
