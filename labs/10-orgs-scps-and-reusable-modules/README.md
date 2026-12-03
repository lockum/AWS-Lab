# Lab 10: Multi-Account AWS Organizations, SCPs & Reusable Platform Golden Modules

> **Read First:** **[Project 10 Study Guide ("What Is What")](../../docs/projects/10-orgs-scps-and-reusable-modules.md)** — plain-English breakdown of Multi-Account AWS Organizations, **SCPs vs. Permission Boundaries vs. IAM Policies**, the Global-Services Region-Lock SCP gotcha, and DRY Golden Modules.

This lab teaches **enterprise scale and governance**:
1. **DRY Platform Engineering (`modules/hardened-s3`):**
   - Instead of repeating 100+ lines of S3 security controls per repo, [`main.tf`](./main.tf) instantiates two compliant, KMS-encrypted, versioned, logged, TLS-only S3 buckets (`release-artifacts` & `dr-backups`) in **7 lines each** using [`../../modules/hardened-s3`](../../modules/hardened-s3/main.tf).
2. **Multi-Account AWS Organizations & Service Control Policies ([`orgs_scp_blueprint.tf`](./orgs_scp_blueprint.tf)):**
   - **Region-Lock SCP:** Blocks unapproved AWS regions while properly exempting global control-plane services (`iam:*`, `sts:*`, `route53:*`, `cloudfront:*`) via `NotAction`.
   - **Baseline Guardrail SCP:** Blocks member-account `Root` activity and prevents even `AdministratorAccess` roles from stopping CloudTrail, deleting GuardDuty, or disabling S3 Account Public Access Block!

---

## How to Run & Verify (100% Free via LocalStack)

```bash
cd labs/10-orgs-scps-and-reusable-modules
make init
make validate
make scan
make apply
make verify
```

---

## Architectural Takeaways & Production Knowledge
- **SCP vs. IAM Permission Boundary:** An **SCP** applies to an entire **AWS Account or OU** (restricting *everyone* inside that account, including `AdministratorAccess` and `root`, except in the Management Account). A **Permission Boundary** applies to an individual **IAM Role** inside a single account.
- **Why Golden Modules Matter:** Shift-left scanners (Trivy) catch mistakes *after* developers write Terraform; **Golden Modules** (`modules/hardened-s3`) make the secure path the *easiest* path from line 1.
