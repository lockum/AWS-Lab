"""
AWS DevSecOps Auto-Remediation Lambda (AWS Equivalent of a Kyverno Mutate Policy).

Triggered by Amazon EventBridge whenever an S3 bucket's PublicAccessBlock is
deleted or weakened. Immediately restores all 4 PublicAccessBlock flags to True
and publishes a structured security alert to SNS.
"""

import json
import logging
import os
from datetime import datetime, timezone

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

SNS_TOPIC_ARN = os.environ["SNS_ALERT_TOPIC_ARN"]
ALLOWED_BUCKET_PREFIX = os.environ["ALLOWED_BUCKET_PREFIX"]


def get_boto_client(service_name: str):
    """Support seamless execution in both LocalStack and real AWS."""
    endpoint_url = os.environ.get("AWS_ENDPOINT_URL")
    if endpoint_url:
        return boto3.client(service_name, endpoint_url=endpoint_url)
    return boto3.client(service_name)


def extract_bucket_name(event: dict) -> str:
    """Extract target S3 bucket name from EventBridge CloudTrail event or test payload."""
    if "bucket_name" in event:
        return event["bucket_name"]
    detail = event.get("detail", {})
    req_params = detail.get("requestParameters", {})
    return req_params.get("bucketName", "")


def handler(event: dict, _context) -> dict:
    logger.info("Received security event: %s", json.dumps(event))
    bucket_name = extract_bucket_name(event)

    if not bucket_name or not bucket_name.startswith(ALLOWED_BUCKET_PREFIX):
        msg = f"Ignored event for out-of-scope bucket: {bucket_name}"
        logger.warning(msg)
        return {"status": "ignored", "reason": msg}

    s3 = get_boto_client("s3")
    sns = get_boto_client("sns")

    # 1. Auto-remediate: immediately lock down all 4 PublicAccessBlock flags
    s3.put_public_access_block(
        Bucket=bucket_name,
        PublicAccessBlockConfiguration={
            "BlockPublicAcls": True,
            "IgnorePublicAcls": True,
            "BlockPublicPolicy": True,
            "RestrictPublicBuckets": True,
        },
    )
    logger.info("Auto-remediated PublicAccessBlock on bucket: %s", bucket_name)

    # 2. Publish structured security incident notification to encrypted SNS topic
    incident = {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "severity": "HIGH",
        "control": "S3-PUBLIC-ACCESS-AUTO-REMEDIATION",
        "bucket": bucket_name,
        "action_taken": "Restored all 4 PublicAccessBlock flags to True",
        "trigger_event": event.get("detail", {}).get("eventName", "ManualDriftSimulation"),
    }

    sns.publish(
        TopicArn=SNS_TOPIC_ARN,
        Subject=f"[AUTO-REMEDIATED] S3 Public Drift Blocked: {bucket_name}"[:100],
        Message=json.dumps(incident, indent=2),
    )

    return {"status": "remediated", "incident": incident}
