"""GET /metrics — recent CPU, memory, network for the ASG."""
from __future__ import annotations

import json
import logging
import os
from datetime import datetime, timedelta, timezone

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

ASG_NAME = os.environ["ASG_NAME"]
cw = boto3.client("cloudwatch")


def _series(namespace: str, metric: str, stat: str = "Average", period: int = 60, hours: int = 1, extra_dims=None):
    end = datetime.now(timezone.utc)
    start = end - timedelta(hours=hours)
    dims = [{"Name": "AutoScalingGroupName", "Value": ASG_NAME}]
    if extra_dims:
        dims.extend(extra_dims)
    resp = cw.get_metric_statistics(
        Namespace=namespace,
        MetricName=metric,
        Dimensions=dims,
        StartTime=start,
        EndTime=end,
        Period=period,
        Statistics=[stat],
    )
    points = sorted(resp.get("Datapoints", []), key=lambda p: p["Timestamp"])
    return [{"t": p["Timestamp"].isoformat(), "v": round(p[stat], 2)} for p in points]


def lambda_handler(event, context):
    try:
        hours = int(event.get("queryStringParameters", {}).get("hours", "1"))
    except (TypeError, ValueError, AttributeError):
        hours = 1
    hours = max(1, min(hours, 24))

    body = {
        "asg": ASG_NAME,
        "window_hours": hours,
        "cpu":            _series("AWS/EC2", "CPUUtilization", hours=hours),
        "network_in":     _series("AWS/EC2", "NetworkIn", hours=hours),
        "network_out":    _series("AWS/EC2", "NetworkOut", hours=hours),
        "memory_pct":     _series("CWAgent", "mem_used_percent", hours=hours),
        "desired":        _series("AWS/AutoScaling", "GroupDesiredCapacity", hours=hours),
        "in_service":     _series("AWS/AutoScaling", "GroupInServiceInstances", hours=hours),
    }

    return {
        "statusCode": 200,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
            "Cache-Control": "no-store",
        },
        "body": json.dumps(body),
    }
