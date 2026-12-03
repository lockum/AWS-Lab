# Project 09 Notebook: Serverless Architecture (API Gateway, Lambda & DynamoDB)

> **Lab Code:** [`labs/09-serverless-apigw-lambda-dynamodb`](../../labs/09-serverless-apigw-lambda-dynamodb/)

This notebook covers AWS's flagship **scale-to-zero serverless stack** — how API Gateway, AWS Lambda, and Amazon DynamoDB replace traditional web servers and relational databases for high-scale, event-driven workloads.

---

## Services & Terms Explained

### 1. Amazon API Gateway (REST API vs. HTTP API)
- **What it is:** Fully managed L7 API front door handling TLS termination, rate limiting/throttling, JWT/IAM/Cognito authentication, request validation, and routing to Lambda or private backends.
- **REST API (`v1`) vs. HTTP API (`v2`):**
  - **REST API (`aws_api_gateway_rest_api`):** Full enterprise feature set — WAF integration, API Keys/Usage Plans, Private VPC-only APIs, per-method caching.
  - **HTTP API (`aws_apigatewayv2_api`):** ~70% cheaper and lower latency, native OIDC/JWT authorizers, ideal for lightweight proxy APIs.
- **On-Prem / GCP / Azure Equivalent:** Kong / Envoy API Gateway / GCP API Gateway / Azure API Management.

### 2. Amazon DynamoDB (Serverless NoSQL Database)
- **What it is:** Single-digit-millisecond key-value and document database that replicates synchronously across **3 Availability Zones automatically** with zero servers or connection pools!
- **Key Concepts:**
  - **Partition Key (`PK`) & Sort Key (`SK`):** Determines how data is hashed across storage partitions.
  - **On-Demand (`PAY_PER_REQUEST`) vs. Provisioned Capacity (`RCU`/`WCU`):** On-Demand scales instantly from 0 to thousands of req/s and costs **$0 when idle** (plus **25 GB storage is free forever** in AWS Free Tier).
  - **Point-in-Time Recovery (`PITR`):** Continuous per-second backups for the last **35 days** — protects against accidental table/item deletion.
  - **DynamoDB Streams:** Change-Data-Capture (CDC) stream emitting every insert/update/delete event to Lambda (great for event-driven pipelines).
- **On-Prem / GCP / Azure Equivalent:** Cassandra / ScyllaDB / GCP Firestore or Bigtable / Azure Cosmos DB.

### 3. Why Serverless Loves DynamoDB Over RDS (Without RDS Proxy)
- Traditional PostgreSQL/MySQL uses heavyweight TCP connections. If 1,000 Lambda containers spin up during a traffic spike, they open 1,000 DB connections and exhaust PostgreSQL (`FATAL: sorry, too many clients already`) unless you put **RDS Proxy** in front.
- **DynamoDB speaks stateless HTTPS** (via AWS IAM SigV4 over your free Lab 01 DynamoDB Gateway Endpoint!) — 10,000 concurrent Lambdas talk to DynamoDB effortlessly with zero connection-pool exhaustion.
