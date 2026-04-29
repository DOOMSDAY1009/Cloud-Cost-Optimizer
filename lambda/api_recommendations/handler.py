"""GET /recommendations — returns the latest cost-optimizer report from S3."""
from __future__ import annotations

import json
import logging
import os

import boto3
from botocore.exceptions import ClientError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

REPORTS_BUCKET = os.environ["REPORTS_BUCKET"]
s3 = boto3.client("s3")


def lambda_handler(event, context):
    try:
        obj = s3.get_object(Bucket=REPORTS_BUCKET, Key="reports/latest.json")
        report = json.loads(obj["Body"].read().decode("utf-8"))
    except s3.exceptions.NoSuchKey:
        return {
            "statusCode": 200,
            "headers": {"Content-Type": "application/json", "Access-Control-Allow-Origin": "*"},
            "body": json.dumps({"status": "no_report_yet", "findings": [], "summary": {}}),
        }
    except ClientError as exc:
        logger.error("S3 error: %s", exc)
        return {
            "statusCode": 502,
            "headers": {"Content-Type": "application/json", "Access-Control-Allow-Origin": "*"},
            "body": json.dumps({"error": "s3_unavailable", "detail": str(exc)}),
        }

    return {
        "statusCode": 200,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
            "Cache-Control": "max-age=60",
        },
        "body": json.dumps(report),
    }
