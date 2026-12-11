#!/usr/bin/env python3
"""Reject CI targets outside the reviewed SSH deployment inventory."""
import argparse
import json
from pathlib import Path

TARGETS = json.loads(
    (Path(__file__).resolve().parent.parent / "infrastructure/deployment-targets.json").read_text()
)


def validate_target(host, target):
    if host not in TARGETS or target != f"luna@{TARGETS[host]}":
        raise ValueError("Deployment target must exactly match the reviewed host, user and Tailscale IPv4")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("host")
    parser.add_argument("target")
    args = parser.parse_args()
    try:
        validate_target(args.host, args.target)
    except ValueError as error:
        parser.error(str(error))
