# AWS Architecture & Troubleshooting Handbook

Practical engineering knowledge for operating, securing, and debugging production AWS workloads day-to-day.

---

## 1. The 7-Layer `AccessDenied` Debugging Checklist

When a workload (EC2, Lambda, or Kubernetes Pod) gets `AccessDenied` in AWS, **never randomly widen IAM policies to `"*"`**. Walk down all **7 evaluation layers** in order:

```mermaid
flowchart TD
  L1["1. Service Control Policy (SCP)<br/>Does the AWS Organization allow this service/region in this account?"]
  L2["2. Resource-Based Policy<br/>Does the S3 Bucket / KMS Key / SQS Queue / ECR Repo policy allow or explicitly deny this caller?"]
  L3["3. IAM Permission Boundary<br/>Is the IAM Role capped by a Permission Boundary blocking this action or region?"]
  L4["4. Session Policy<br/>Were extra restrictions passed during sts:AssumeRole or OIDC federation?"]
  L5["5. Identity-Based Policy<br/>Does the IAM Policy attached to the Role explicitly Allow the exact Action + Resource ARN?"]
  L6["6. VPC Endpoint Policy<br/>If traffic routes through a PrivateLink / Gateway Endpoint, does the Endpoint Policy allow this bucket/account?"]
  L7["7. KMS Key Policy (The Silent Blocker!)<br/>Even if S3 allows GetObject/PutObject, if the bucket uses SSE-KMS (CMK), does the caller ALSO have kms:Decrypt / kms:GenerateDataKey?"]

  L1 --> L2 --> L3 --> L4 --> L5 --> L6 --> L7
```

> **Pro Tip (#7 catches 50% of engineers):** If S3 returns `AccessDenied` even though `s3:GetObject` is clearly allowed, check whether the S3 object is encrypted with a **Customer Managed KMS Key (CMK)**. AWS Managed Keys (`aws/s3`) work transparently, whereas **CMKs require explicit `kms:Decrypt` (reads) and `kms:GenerateDataKey` (writes)** in both the IAM Policy *and* the KMS Key Policy!

---

## 2. Network Connectivity Debugging Checklist ("Why Is My Connection Timing Out?")

**Rule of Thumb in AWS:**
- **`Connection Refused` / Instant `AccessDenied`** = Network packet reached the target (or IAM endpoint), and the process/API actively rejected it.
- **`Connection Timed Out` (Hangs 30s+)** = Silent packet drop at L3/L4! Check these **5 places**:

1. **Source Security Group Egress:** Did you restrict outbound rules (`egress`) on the client's Security Group and forget to allow the destination port / prefix list (e.g., S3 Gateway Prefix List `pl-xxx` on TCP `443`)?
2. **Destination Security Group Ingress:** If using **Security Group Chaining** (`referenced_security_group_id`), verify the client ENI actually has that exact source SG attached.
3. **Symmetric Route Tables (Forward + Return!):**
   - For **VPC Peering / Transit Gateway / VPN**, verify **both** the source subnet's Route Table (`dest -> pcx/tgw`) **and** the destination subnet's Route Table (`source -> pcx/tgw`).
4. **Stateless Network ACLs (Ephemeral Return Ports!):**
   - Security Groups are stateful; **NACLs are stateless**. If a Data Subnet NACL allows inbound TCP `5432`, its outbound NACL **must** allow TCP `1024–65535` back to the App Subnet CIDR, or return SYN-ACK packets are silently dropped!
5. **Private DNS Resolution on VPC:**
   - Ensure `enable_dns_support = true` and `enable_dns_hostnames = true` on the VPC; otherwise Route 53 Private Hosted Zones and Interface VPC Endpoint private DNS names won't resolve.

---

## 3. Core AWS Production Design Rules

| Domain | Anti-Pattern (Avoid) | Production Standard (Use Instead) |
|---|---|---|
| **Server Access** | Bastion hosts + SSH Port `22` + `.pem` keys | **SSM Session Manager** (IAM-audited shell over HTTPS, 0 open inbound ports!) |
| **EC2 Metadata** | IMDSv1 (`http://169.254.169.254` plain GET — vulnerable to SSRF!) | **IMDSv2 Required** (`http_tokens = "required"`, session-oriented PUT token) |
| **Pod Identity** | Attaching app policies to EC2 Worker Node IAM Role | **EKS Pod Identity** (`pods.eks.amazonaws.com`) or **IRSA** per `ServiceAccount` |
| **Database Auth** | Long-lived DB passwords stored in `.env` or ConfigMaps | **RDS IAM Database Authentication** (15-min STS tokens) or **Secrets Manager Rotation** |
| **Multi-Account** | Putting Dev, Staging, and Prod inside one AWS account | **AWS Organizations** (separate accounts per env + Log Archive + Security) with **SCPs** |
| **Terraform Scale** | Copy-pasting 100 lines of S3 hardening into 20 repos | Versioned **Child Modules** (`modules/hardened-s3`) enforcing org defaults automatically |
