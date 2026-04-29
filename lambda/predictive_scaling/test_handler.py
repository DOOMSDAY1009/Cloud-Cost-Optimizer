"""Tests for the dependency-free regression / EWMA helpers."""
import os

os.environ.setdefault("AWS_DEFAULT_REGION", "us-east-1")
os.environ.setdefault("ASG_NAME", "test-asg")
os.environ.setdefault("SNS_TOPIC_ARN", "arn:aws:sns:us-east-1:123:test")

import handler  # noqa: E402


def test_linreg_perfect_line():
    slope, intercept, r2 = handler._linreg([1, 2, 3, 4, 5], [2, 4, 6, 8, 10])
    assert abs(slope - 2.0) < 1e-9
    assert abs(intercept) < 1e-9
    assert abs(r2 - 1.0) < 1e-9


def test_linreg_flat():
    slope, intercept, r2 = handler._linreg([1, 2, 3, 4, 5], [5, 5, 5, 5, 5])
    assert slope == 0.0
    assert intercept == 5.0
    assert r2 == 0.0


def test_linreg_too_few_points():
    slope, intercept, r2 = handler._linreg([1], [10])
    assert (slope, intercept, r2) == (0.0, 10.0, 0.0)


def test_ewma_steady():
    assert abs(handler._ewma([10] * 10) - 10.0) < 1e-9


def test_ewma_empty():
    assert handler._ewma([]) == 0.0
