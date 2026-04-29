"""GET /cost-analysis — current spend, forecast, breakdown by service."""
from __future__ import annotations

import json
import logging
from datetime import date, timedelta

import boto3
from botocore.exceptions import ClientError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

ce = boto3.client("ce", region_name="us-east-1")  # Cost Explorer is global, lives in us-east-1


def _mtd_by_service():
    today = date.today()
    start = today.replace(day=1).isoformat()
    end = today.isoformat()
    if start == end:
        end = (today + timedelta(days=1)).isoformat()
    resp = ce.get_cost_and_usage(
        TimePeriod={"Start": start, "End": end},
        Granularity="MONTHLY",
        Metrics=["UnblendedCost"],
        GroupBy=[{"Type": "DIMENSION", "Key": "SERVICE"}],
    )
    items = []
    for r in resp.get("ResultsByTime", []):
        for g in r["Groups"]:
            amount = float(g["Metrics"]["UnblendedCost"]["Amount"])
            if amount <= 0:
                continue
            items.append({"service": g["Keys"][0], "cost_usd": round(amount, 2)})
    items.sort(key=lambda x: x["cost_usd"], reverse=True)
    return items


def _daily_30d():
    today = date.today()
    start = (today - timedelta(days=30)).isoformat()
    end = today.isoformat()
    resp = ce.get_cost_and_usage(
        TimePeriod={"Start": start, "End": end},
        Granularity="DAILY",
        Metrics=["UnblendedCost"],
    )
    return [
        {
            "date": r["TimePeriod"]["Start"],
            "cost_usd": round(float(r["Total"]["UnblendedCost"]["Amount"]), 2),
        }
        for r in resp.get("ResultsByTime", [])
    ]


def _forecast():
    today = date.today()
    end_of_month = (today.replace(day=28) + timedelta(days=4)).replace(day=1) - timedelta(days=1)
    start = today.isoformat()
    end = end_of_month.isoformat()
    if start >= end:
        return None
    try:
        resp = ce.get_cost_forecast(
            TimePeriod={"Start": start, "End": end},
            Metric="UNBLENDED_COST",
            Granularity="MONTHLY",
        )
        return round(float(resp["Total"]["Amount"]), 2)
    except ClientError as exc:
        logger.warning("Forecast unavailable: %s", exc)
        return None


def lambda_handler(event, context):
    try:
        by_service = _mtd_by_service()
        daily = _daily_30d()
        forecast = _forecast()
        mtd_total = round(sum(s["cost_usd"] for s in by_service), 2)

        body = {
            "month_to_date_usd": mtd_total,
            "month_end_forecast_usd": forecast,
            "by_service": by_service[:15],
            "daily_30d": daily,
        }
    except ClientError as exc:
        logger.error("Cost Explorer error: %s", exc)
        return {
            "statusCode": 502,
            "headers": {"Content-Type": "application/json", "Access-Control-Allow-Origin": "*"},
            "body": json.dumps({"error": "cost_explorer_unavailable", "detail": str(exc)}),
        }

    return {
        "statusCode": 200,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
            "Cache-Control": "max-age=300",
        },
        "body": json.dumps(body),
    }
