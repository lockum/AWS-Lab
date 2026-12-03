output "monitored_bucket_name" {
  description = "Name of the S3 bucket protected by EventBridge and Lambda auto-remediation."
  value       = aws_s3_bucket.monitored_assets.id
}

output "remediator_lambda_name" {
  description = "Name of the Python 3.12 auto-remediation Lambda function."
  value       = aws_lambda_function.s3_public_remediator.function_name
}

output "eventbridge_rule_name" {
  description = "Name of the EventBridge drift detection rule."
  value       = aws_cloudwatch_event_rule.s3_public_drift.name
}

output "sns_alert_topic_arn" {
  description = "ARN of the KMS-encrypted SNS topic receiving auto-remediation incident alerts."
  value       = aws_sns_topic.security_alerts.arn
}

output "dlq_url" {
  description = "URL of the KMS-encrypted SQS Dead-Letter Queue for failed remediation events."
  value       = aws_sqs_queue.remediation_dlq.url
}

output "remediation_kms_key_arn" {
  description = "ARN of the dedicated KMS CMK encrypting logs, SNS alerts, and SQS DLQ."
  value       = aws_kms_key.remediation.arn
}
