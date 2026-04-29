"""
Predictive Scaling Lambda.

Pulls the past 24h of ASG CPU at 5-minute granularity, fits a simple linear
regression to forecast CPU 30 minutes ahead, and pre-emptively bumps ASG
desired capacity if the forecast crosses the scale-out threshold. Falls back
to a rule-based EWMA when the regression's R^2 is too low to trust.

This is intentionally dependency-free (no numpy / sklearn) so the deployment
zip stays tiny.
"""
from __future__ import annotations

import json
import logging
import os
from datetime import datetime, timedelta, timezone

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

ASG_NAME = os.environ["ASG_NAME"]
SNS_TOPIC_ARN = os.environ["SNS_TOPIC_ARN"]
SCALE_OUT_THRESHOLD = float(os.environ.get("SCALE_OUT_CPU_THRESHOLD", "70"))
HORIZON_MINUTES = int(os.environ.get("FORECAST_HORIZON_MIN", "30"))

cw = boto3.client("cloudwatch")
asg = boto3.client("autoscaling")
sns = boto3.client("sns")


def _cpu_history(hours: int = 24, period: int = 300) -> list[tuple[datetime, float]]:
    end = datetime.now(timezone.utc)
    start = end - timedelta(hours=hours)
    resp = cw.get_metric_statistics(
        Namespace="AWS/EC2",
        MetricName="CPUUtilization",
        Dimensions=[{"Name": "AutoScalingGroupName", "Value": ASG_NAME}],
        StartTime=start,
        EndTime=end,
        Period=period,
        Statistics=["Average"],
    )
    points = sorted(resp.get("Datapoints", []), key=lambda p: p["Timestamp"])
    return [(p["Timestamp"], p["Average"]) for p in points]


def _linreg(xs: list[float], ys: list[float]) -> tuple[float, float, float]:
    """Returns (slope, intercept, r_squared)."""
    n = len(xs)
    if n < 2:
        return 0.0, ys[0] if ys else 0.0, 0.0
    mx = sum(xs) / n
    my = sum(ys) / n
    sxx = sum((x - mx) ** 2 for x in xs)
    sxy = sum((x - mx) * (y - my) for x, y in zip(xs, ys))
    syy = sum((y - my) ** 2 for y in ys)
    if sxx == 0:
        return 0.0, my, 0.0
    slope = sxy / sxx
    intercept = my - slope * mx
    r2 = 0.0 if syy == 0 else (sxy * sxy) / (sxx * syy)
    return slope, intercept, r2


def _ewma(ys: list[float], alpha: float = 0.3) -> float:
    if not ys:
        return 0.0
    s = ys[0]
    for y in ys[1:]:
        s = alpha * y + (1 - alpha) * s
    return s


def _current_capacity() -> dict:
    resp = asg.describe_auto_scaling_groups(AutoScalingGroupNames=[ASG_NAME])
    g = resp["AutoScalingGroups"][0]
    return {
        "min": g["MinSize"],
        "max": g["MaxSize"],
        "desired": g["DesiredCapacity"],
        "in_service": sum(1 for i in g["Instances"] if i["LifecycleState"] == "InService"),
    }


def lambda_handler(event, context):
    history = _cpu_history()
    if len(history) < 12:
        logger.info("Not enough history (%d points); skipping.", len(history))
        return {"status": "insufficient_data", "points": len(history)}

    epoch0 = history[0][0].timestamp()
    xs = [(t.timestamp() - epoch0) / 60.0 for t, _ in history]   # minutes from start
    ys = [v for _, v in history]

    slope, intercept, r2 = _linreg(xs, ys)
    last_x = xs[-1]
    forecast_x = last_x + HORIZON_MINUTES

    if r2 >= 0.4:
        forecast_cpu = slope * forecast_x + intercept
        method = "linear_regression"
    else:
        forecast_cpu = _ewma(ys[-12:])
        method = "ewma_fallback"

    forecast_cpu = max(0.0, min(forecast_cpu, 100.0))
    capacity = _current_capacity()

    decision = "hold"
    new_desired = capacity["desired"]

    if forecast_cpu >= SCALE_OUT_THRESHOLD and capacity["desired"] < capacity["max"]:
        new_desired = min(capacity["desired"] + 1, capacity["max"])
        decision = "pre_scale_out"
        asg.set_desired_capacity(
            AutoScalingGroupName=ASG_NAME,
            DesiredCapacity=new_desired,
            HonorCooldown=False,
        )
        sns.publish(
            TopicArn=SNS_TOPIC_ARN,
            Subject=f"[CCO] Predictive scale-out: {capacity['desired']} -> {new_desired}",
            Message=(
                f"Predictive scaling pre-empted scale-out for {ASG_NAME}.\n"
                f"Forecast CPU in {HORIZON_MINUTES}m: {forecast_cpu:.1f}% "
                f"(threshold {SCALE_OUT_THRESHOLD}%)\n"
                f"Method: {method}, R^2={r2:.3f}\n"
                f"Capacity: {capacity['desired']} -> {new_desired}\n"
            ),
        )

    result = {
        "status": "ok",
        "method": method,
        "r_squared": round(r2, 3),
        "slope_per_min": round(slope, 3),
        "current_avg_cpu": round(ys[-1], 2),
        "forecast_horizon_min": HORIZON_MINUTES,
        "forecast_cpu_pct": round(forecast_cpu, 2),
        "scale_out_threshold_pct": SCALE_OUT_THRESHOLD,
        "capacity": capacity,
        "new_desired": new_desired,
        "decision": decision,
    }
    logger.info("Predictive scaling: %s", json.dumps(result))
    return result
