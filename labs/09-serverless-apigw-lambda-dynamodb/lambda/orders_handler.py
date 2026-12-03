"""
Serverless Orders Microservice Handler (API Gateway -> Lambda -> DynamoDB).
"""

import json
import os
import uuid
from datetime import datetime, timezone

import boto3

TABLE_NAME = os.environ["DYNAMODB_TABLE"]


def get_table():
    endpoint_url = os.environ.get("AWS_ENDPOINT_URL")
    if endpoint_url:
        dynamodb = boto3.resource("dynamodb", endpoint_url=endpoint_url)
    else:
        dynamodb = boto3.resource("dynamodb")
    return dynamodb.Table(TABLE_NAME)


def handler(event: dict, _context) -> dict:
    method = event.get("httpMethod", "GET")
    table = get_table()

    if method == "POST":
        body = json.loads(event.get("body") or "{}")
        order_id = f"ord-{uuid.uuid4().hex[:8]}"
        item = {
            "order_id": order_id,
            "item": str(body.get("item", "aws-handbook")),
            "status": "CONFIRMED",
            "created_at": datetime.now(timezone.utc).isoformat(),
        }
        table.put_item(Item=item)
        return {
            "statusCode": 201,
            "headers": {"Content-Type": "application/json"},
            "body": json.dumps(item),
        }

    resp = table.scan(Limit=20)
    return {
        "statusCode": 200,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps({"count": resp.get("Count", 0), "orders": resp.get("Items", [])}),
    }
