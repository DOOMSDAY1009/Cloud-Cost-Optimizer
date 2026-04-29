"""
Cost Optimizer Lambda.

Analyzes CloudWatch CPU metrics for all running EC2 instances managed by the
ASG, identifies underutilized ones, optionally stops them, writes a JSON +
CSV report to S3, and publishes a summary to SNS.

Triggered hourly by EventBridge.
"""
from __future__ import annotations

import csv
import io
import json
import logging
import os
from datetime import datetime, timedelta, timezone
from typing import Any

import boto3
from botocore.exceptions import ClientError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

REPORTS_BUCKET = os.environ["REPORTS_BUCKET"]
SNS_TOPIC_ARN = os.environ["SNS_TOPIC_ARN"]
ASG_NAME = os.environ["ASG_NAME"]
IDLE_CPU_THRESHOLD = float(os.environ.get("IDLE_CPU_THRESHOLD", "10"))
IDLE_HOURS = int(os.environ.get("IDLE_HOURS", "24"))
AUTO_STOP = os.environ.get("AUTO_STOP", "false").lower() == "true"

ec2 = boto3.client("ec2")
cw = boto3.client("cloudwatch")
asg = boto3.client("autoscaling")
s3 = boto3.client("s3")
sns = boto3.client("sns")


def _list_asg_instance_ids() -> list[str]:
    resp = asg.describe_auto_scaling_groups(AutoScalingGroupNames=[ASG_NAME])
    groups = resp.get("AutoScalingGroups", [])
    if not groups:
        return []
    return [i["InstanceId"] for i in groups[0]["Instances"] if i["LifecycleState"] == "InService"]


def _avg_cpu(instance_id: str, hours: int) -> float | None:
    end = datetime.now(timezone.utc)
    start = end - timedelta(hours=hours)
    resp = cw.get_metric_statistics(
        Namespace="AWS/EC2",
        MetricName="CPUUtilization",
        Dimensions=[{"Name": "InstanceId", "Value": instance_id}],
        StartTime=start,
        EndTime=end,
        Period=3600,
        Statistics=["Average"],
    )
    points = resp.get("Datapoints", [])
    if not points:
        return None
    return sum(p["Average"] for p in points) / len(points)


def _hourly_cost_estimate(instance_type: str) -> float:
    # Rough sticker prices (us-east-1, on-demand). Replace with the Pricing API
    # for production accuracy; this is good enough for dashboard estimates.
    table = {
        "t3.nano":   0.0052,
        "t3.micro":  0.0104,
        "t3.small":  0.0208,
        "t3.medium": 0.0416,
        "t3.large":  0.0832,
        "t3.xlarge": 0.1664,
        "m5.large":  0.096,
        "m5.xlarge": 0.192,
        "c5.large":  0.085,
        "c5.xlarge": 0.17,
    }
    return table.get(instance_type, 0.05)


def _describe(instance_ids: list[str]) -> dict[str, dict[str, Any]]:
    if not instance_ids:
        return {}
    resp = ec2.describe_instances(InstanceIds=instance_ids)
    out: dict[str, dict[str, Any]] = {}
    for r in resp["Reservations"]:
        for i in r["Instances"]:
            out[i["InstanceId"]] = {
                "InstanceType": i["InstanceType"],
                "LaunchTime": i["LaunchTime"].isoformat(),
                "State": i["State"]["Name"],
                "AvailabilityZone": i["Placement"]["AvailabilityZone"],
            }
    return out


def lambda_handler(event, context):
    logger.info("Cost optimizer starting")
    instance_ids = _list_asg_instance_ids()
    if not instance_ids:
        logger.info("No InService instances found in ASG %s", ASG_NAME)
        return {"statusCode": 200, "body": json.dumps({"analyzed": 0, "idle": 0})}

    metadata = _describe(instance_ids)
    findings: list[dict[str, Any]] = []
    idle_ids: list[str] = []
    total_cost = 0.0
    potential_savings = 0.0

    for iid in instance_ids:
        meta = metadata.get(iid, {})
        avg = _avg_cpu(iid, IDLE_HOURS)
        hourly = _hourly_cost_estimate(meta.get("InstanceType", ""))
        monthly = hourly * 24 * 30
        total_cost += monthly

        is_idle = avg is not None and avg < IDLE_CPU_THRESHOLD
        if is_idle:
            idle_ids.append(iid)
            potential_savings += monthly

        findings.append({
            "instance_id": iid,
            "instance_type": meta.get("InstanceType"),
            "avg_cpu_pct": round(avg, 2) if avg is not None else None,
            "monthly_cost_estimate_usd": round(monthly, 2),
            "is_idle": is_idle,
            "recommendation": _recommend(avg, meta.get("InstanceType")),
            "az": meta.get("AvailabilityZone"),
        })

    stopped: list[str] = []
    if AUTO_STOP and idle_ids:
        try:
            ec2.stop_instances(InstanceIds=idle_ids)
            stopped = idle_ids
            logger.warning("Auto-stopped idle instances: %s", idle_ids)
        except ClientError as exc:
            logger.error("Failed to stop instances: %s", exc)

    report = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "asg_name": ASG_NAME,
        "evaluation_window_hours": IDLE_HOURS,
        "idle_cpu_threshold_pct": IDLE_CPU_THRESHOLD,
        "auto_stop_enabled": AUTO_STOP,
        "summary": {
            "instances_analyzed": len(findings),
            "idle_instances": len(idle_ids),
            "current_monthly_cost_usd": round(total_cost, 2),
            "potential_monthly_savings_usd": round(potential_savings, 2),
            "stopped_instances": stopped,
        },
        "findings": findings,
    }

    _write_reports(report)
    _notify(report)
    return {"statusCode": 200, "body": json.dumps(report["summary"])}


def _recommend(avg: float | None, instance_type: str | None) -> str:
    if avg is None:
        return "Insufficient metric data — keep monitoring."
    if avg < IDLE_CPU_THRESHOLD:
        return f"Idle (avg CPU {avg:.1f}%). Consider stopping or downsizing."
    if avg < 30:
        return f"Underutilized (avg CPU {avg:.1f}%). Consider downsizing one tier."
    if avg > 80:
        return f"Hot (avg CPU {avg:.1f}%). Consider upsizing or adding capacity."
    return f"Healthy utilization ({avg:.1f}%)."


def _write_reports(report: dict[str, Any]) -> None:
    ts = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H-%M-%S")
    base = f"reports/{datetime.now(timezone.utc).strftime('%Y/%m/%d')}/optimizer-{ts}"

    s3.put_object(
        Bucket=REPORTS_BUCKET,
        Key=f"{base}.json",
        Body=json.dumps(report, indent=2).encode("utf-8"),
        ContentType="application/json",
    )

    csv_buf = io.StringIO()
    writer = csv.DictWriter(csv_buf, fieldnames=list(report["findings"][0].keys()) if report["findings"] else [])
    if report["findings"]:
        writer.writeheader()
        writer.writerows(report["findings"])
    s3.put_object(
        Bucket=REPORTS_BUCKET,
        Key=f"{base}.csv",
        Body=csv_buf.getvalue().encode("utf-8"),
        ContentType="text/csv",
    )

    s3.put_object(
        Bucket=REPORTS_BUCKET,
        Key="reports/latest.json",
        Body=json.dumps(report, indent=2).encode("utf-8"),
        ContentType="application/json",
    )


def _notify(report: dict[str, Any]) -> None:
    s = report["summary"]
    if s["idle_instances"] == 0:
        return
    msg = (
        f"Cost Optimizer Report\n\n"
        f"Analyzed: {s['instances_analyzed']} instances\n"
        f"Idle: {s['idle_instances']}\n"
        f"Current monthly cost: ${s['current_monthly_cost_usd']:.2f}\n"
        f"Potential savings: ${s['potential_monthly_savings_usd']:.2f}\n"
        f"Auto-stopped: {', '.join(s['stopped_instances']) or 'none'}\n"
    )
    sns.publish(
        TopicArn=SNS_TOPIC_ARN,
        Subject=f"[CCO] {s['idle_instances']} idle instance(s) detected",
        Message=msg,
    )
