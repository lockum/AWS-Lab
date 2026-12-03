# =============================================================================
# Real-AWS SIEM Blueprint (CloudTrail + Optional GuardDuty & Security Hub)
# Note:
#   - In real AWS, your FIRST management-event CloudTrail is 100% FREE forever!
#   - In LocalStack 4.2, CloudTrail is a Pro-only API, so we gate with
#     `!var.use_localstack` while scanning 100% of this file via Trivy!
# =============================================================================
resource "aws_cloudtrail" "organization_audit" {
  count = var.use_localstack ? 0 : 1

  name                          = "${local.name_prefix}-multi-region-trail"
  s3_bucket_name                = aws_s3_bucket.audit_archive.id
  include_global_service_events = true
  is_multi_region_trail         = true
  enable_log_file_validation    = true # SHA-256 digest prevents attacker log tampering!
  kms_key_id                    = aws_kms_key.audit.arn
  cloud_watch_logs_group_arn    = "${aws_cloudwatch_log_group.audit_events.arn}:*"
  cloud_watch_logs_role_arn     = aws_iam_role.cloudtrail_cw_delivery.arn

  depends_on = [aws_s3_bucket_policy.audit_archive]
}

resource "aws_guardduty_detector" "threat_detection" {
  count  = (!var.use_localstack && var.enable_paid_threat_detection) ? 1 : 0
  enable = true
}

resource "aws_securityhub_account" "posture_management" {
  count                    = (!var.use_localstack && var.enable_paid_threat_detection) ? 1 : 0
  enable_default_standards = true
}
