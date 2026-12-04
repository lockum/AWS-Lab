# Zero-Cost & Free-Tier Guardrails

This repository is designed so you can learn **production-grade AWS DevSecOps for $0/month**.

---

## Mode 1: LocalStack (Default — 100% Free, No AWS Account Needed)

Every lab defaults to `use_localstack = true`.

```bash
# 1. Start LocalStack from repo root
make up

# 2. Run any lab
cd labs/01-foundations-vpc-iam
make init
make plan
make apply

# 3. Verify with AWS CLI against LocalStack
aws --endpoint-url=http://localhost:4566 ec2 describe-vpcs
```

> **Note on Dummy Credentials:** LocalStack ignores real AWS auth, so `providers.tf` sets dummy `test`/`test` keys *only* when `use_localstack = true`. Those dummy keys are never used against real AWS.
>
> **LocalStack 4.2 Pinning Rule:** Keep `docker-compose.yml` pinned to `localstack/localstack:4.2`. Starting in 2026 (`2026.x` / `latest`), LocalStack exits with code `55` unless you sign up for a `LOCALSTACK_AUTH_TOKEN`, whereas `4.2` runs 100% free with zero account or token!
>
> **LocalStack 4.x XML Gotcha:** Avoid raw `&`, `<`, or `>` characters inside IAM `description` fields — LocalStack's IAM XML serializer does not escape `&`, causing `iam.GetPolicy` to return HTTP `500` and putting Terraform into a 20-minute exponential retry loop. Use `and` instead of `&`.

### What Works Great in LocalStack Community (Free)
- **IAM & STS:** Roles, Policies, Permission Boundaries, OIDC Providers, `AssumeRole`
- **VPC / EC2 Networking:** VPCs, Subnets, Route Tables, Security Groups, NACLs, VPC Endpoints
- **S3:** Buckets, Versioning, Public Access Block, Bucket Policies, KMS Encryption
- **KMS:** Customer Managed Keys, Key Policies, Key Rotation flags
- **Secrets Manager & SSM Parameter Store**
- **Lambda, EventBridge, SQS, SNS, DynamoDB, CloudWatch Logs**

### What Requires Real AWS (or Local `kind`/`k3d` Alternative)
- **ECR & EKS Control Plane** (LocalStack 4.x Pro only) → We gate `aws_ecr_repository` and `aws_eks_cluster` behind `use_localstack = false` while still scanning them with Trivy (`--tf-vars environments/prod.tfvars.example`), and deploy all EKS Pod Identity, IRSA OIDC, KMS, and Pod Secret resources live in LocalStack Community!
- **AWS Config & GuardDuty** (LocalStack Pro only) → We use EventBridge + Lambda auto-remediation locally and document AWS Config rules for real AWS.

---

## Mode 2: Real AWS Free Tier (Optional)

When you want to test a lab in a real AWS account:

1. **Authenticate without static keys:** Use `aws sso login` (IAM Identity Center) or temporary STS credentials — never hardcode keys in `providers.tf` or `.tfvars`.
2. **Pass `-var="use_localstack=false"`:**
   ```bash
   terraform plan -var="use_localstack=false"
   ```
3. **Always `terraform destroy` right after testing!**

### AWS Cost Traps to NEVER Provision Accidentally

| Service | Why It's a Trap | Free / Cheap Alternative |
|---|---|---|
| **NAT Gateway** | ~$0.045/hr (~$32/mo) + data processing | **VPC Gateway Endpoints** (S3/DynamoDB = $0) |
| **VPC Interface Endpoints** | ~$0.01/hr per AZ (~$7.20/mo per endpoint/AZ) | Test in LocalStack; destroy immediately if tested in real AWS |
| **EKS Control Plane** | $0.10/hr (~$73/mo) even with 0 nodes | Validate IaC with Trivy/TFLint; test K8s locally with `kind` |
| **AWS KMS CMK** | $1/month per active key in real AWS | Free in LocalStack; schedule deletion (7-day min) in real AWS |
| **RDS Multi-AZ / Aurora** | Not covered by Free Tier | Single-AZ `db.t3.micro` (Free Tier eligible) or DynamoDB |
| **AWS WAF / Shield Advanced** | Monthly base fees | Keep out of Free Tier labs |

### Recommended Real-AWS Safety Net (Do This First If You Open an AWS Account)
1. Enable **AWS Budgets** with a **$1.00 zero-spend alert** (email notification at 80% and 100%).
2. Enable **MFA** on the root account and never use the root user for daily work.
3. Never create IAM Users with static access keys — use IAM Identity Center (AWS SSO) or OIDC Roles.
