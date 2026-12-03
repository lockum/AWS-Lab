output "release_artifacts_bucket" {
  description = "Hardened S3 bucket created via reusable Golden Module (modules/hardened-s3)."
  value       = module.release_artifacts_bucket.bucket_id
}

output "dr_backups_bucket" {
  description = "Second Hardened S3 bucket created via reusable Golden Module (180-day retention)."
  value       = module.dr_backups_bucket.bucket_id
}

output "compiled_region_lock_scp_json" {
  description = "Compiled Region-Lock Service Control Policy JSON (notice NotAction global exemptions!)."
  value       = data.aws_iam_policy_document.scp_region_lock.json
}

output "compiled_baseline_scp_json" {
  description = "Compiled Baseline Guardrails SCP JSON (blocks Root user and CloudTrail tampering)."
  value       = data.aws_iam_policy_document.scp_baseline_guardrails.json
}
