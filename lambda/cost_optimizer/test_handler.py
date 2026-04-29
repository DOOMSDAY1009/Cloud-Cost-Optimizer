"""Smoke tests for the cost optimizer's pure helpers (no AWS calls)."""
import os

os.environ.setdefault("AWS_DEFAULT_REGION", "us-east-1")
os.environ.setdefault("REPORTS_BUCKET", "test-bucket")
os.environ.setdefault("SNS_TOPIC_ARN", "arn:aws:sns:us-east-1:123:test")
os.environ.setdefault("ASG_NAME", "test-asg")

import handler  # noqa: E402


def test_recommend_idle():
    msg = handler._recommend(2.0, "t3.micro")
    assert "Idle" in msg


def test_recommend_underutilized():
    msg = handler._recommend(20.0, "t3.micro")
    assert "Underutilized" in msg


def test_recommend_hot():
    msg = handler._recommend(95.0, "t3.micro")
    assert "Hot" in msg


def test_recommend_healthy():
    msg = handler._recommend(50.0, "t3.micro")
    assert "Healthy" in msg


def test_recommend_no_data():
    msg = handler._recommend(None, "t3.micro")
    assert "Insufficient" in msg


def test_hourly_cost_known():
    assert handler._hourly_cost_estimate("t3.micro") > 0


def test_hourly_cost_unknown_falls_back():
    assert handler._hourly_cost_estimate("totally.bogus") == 0.05
