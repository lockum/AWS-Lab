output "audit_archive_bucket_name" {
  description = "Name of the 5-point hardened S3 bucket storing immutable CloudTrail archives."
  value       = aws_s3_bucket.audit_archive.id
}

output "audit_log_group_name" {
  description = "Name of the KMS-encrypted CloudWatch Log Group receiving audit events."
  value       = aws_cloudwatch_log_group.audit_events.name
}

output "root_usage_alarm_name" {
  description = "Name of the CIS 4.3 CloudWatch Alarm detecting AWS Root account usage."
  value       = aws_cloudwatch_metric_alarm.root_account_usage.alarm_name
}

output "unauthorized_calls_alarm_name" {
  description = "Name of the CIS 4.1 CloudWatch Alarm detecting spikes in AccessDenied API calls."
  value       = aws_cloudwatch_metric_alarm.unauthorized_api_calls.alarm_name
}

output "soc_alert_topic_arn" {
  description = "ARN of the KMS-encrypted SNS topic receiving critical CIS security alarms."
  value       = aws_sns_topic.soc_critical_alerts.arn
}

output "soc_auditor_role_arn" {
  description = "ARN of the read-only SOC investigator IAM role (cannot delete or tamper with logs)."
  value       = aws_iam_role.soc_auditor.arn
}
