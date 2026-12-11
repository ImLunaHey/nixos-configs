#!/usr/bin/env python3
"""Reject CI targets outside the reviewed SSH deployment inventory."""
import argparse
import json
import subprocess
import time
from pathlib import Path

TARGETS = json.loads(
    (Path(__file__).resolve().parent.parent / "infrastructure/deployment-targets.json").read_text()
)


def validate_target(host, target):
    if host not in TARGETS or target != f"luna@{TARGETS[host]}":
        raise ValueError("Deployment target must exactly match the reviewed host, user and Tailscale IPv4")


def validate_targets(raw):
    targets = json.loads(raw)
    if not isinstance(targets, list) or not targets:
        raise ValueError("Select at least one deployment target")
    seen = set()
    for item in targets:
        if not isinstance(item, dict) or set(item) != {"host", "target"}:
            raise ValueError("Each target needs exactly host and target")
        host, target = item["host"], item["target"]
        if not isinstance(host, str) or not isinstance(target, str):
            raise ValueError("Host and target must be strings")
        validate_target(host, target)
        if host in seen:
            raise ValueError("Duplicate deployment host")
        seen.add(host)
    return targets


def probe_targets(targets):
    # Lake always owns state, even if this run deploys only another host.
    destinations = {f"luna@{TARGETS['lake']}", *(item["target"] for item in targets)}
    for target in sorted(destinations):
        address = target.rsplit("@", 1)[1]
        for attempt in range(12):
            route = json.loads(subprocess.check_output(
                ["ip", "-j", "route", "get", address], timeout=5))
            if not route or route[0].get("dev") != "tailscale0":
                raise RuntimeError("Deployment route must use tailscale0")
            try:
                result = subprocess.run(
                    ["ssh", "-o", "ConnectTimeout=5", target, "true"], timeout=8)
                if result.returncode == 0:
                    break
            except subprocess.TimeoutExpired:
                pass
            if attempt == 11:
                raise RuntimeError("Authenticated deployment SSH did not become ready")
            time.sleep(2)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--list", action="store_true", help="Validate a JSON target list")
    mode.add_argument("--probe", action="store_true", help="Validate targets, then check VPN routes and SSH")
    parser.add_argument("host_or_targets")
    parser.add_argument("target", nargs="?")
    args = parser.parse_args()
    try:
        if args.list or args.probe:
            if args.target is not None:
                raise ValueError("List mode accepts only one JSON argument")
            targets = validate_targets(args.host_or_targets)
            if args.probe:
                probe_targets(targets)
        else:
            validate_target(args.host_or_targets, args.target)
    except ValueError as error:
        parser.error(str(error))
