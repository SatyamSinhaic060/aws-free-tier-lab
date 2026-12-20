"""Minimal health-check Lambda handler for the AWS Free Plan security lab."""

import json
import os
from datetime import datetime, timezone


def lambda_handler(event, context):
    """Return a safe JSON status payload with no secrets or sensitive data."""
    return {
        "statusCode": 200,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(
            {
                "status": "ok",
                "service": "aws-free-tier-lab-health",
                "environment": os.environ.get("LAB_ENVIRONMENT", "lab"),
                "timestamp_utc": datetime.now(timezone.utc).isoformat(),
            }
        ),
    }
