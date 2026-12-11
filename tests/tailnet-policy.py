"""Offline regression checks for this policy's deliberately small grant subset.

This is not Tailscale's validator. The live provider plan still checks policy
syntax and tests against actual device ownership, tags and users before apply.
Unknown selectors or grant features fail closed here rather than being ignored.
"""
import ipaddress
import json
import re
import sys
from pathlib import Path

policy = json.load(open(sys.argv[1]))
owner = "ImLunaHey@github"
guest = "rachel.burman@gmail.com"
# Ownership/tag fixtures from the 2026-12-11 device audit. In particular, tagged
# servers do NOT inherit their enrolling user's grants.
nodes = {
    "100.75.169.97": (None, {"tag:server"}),
    "100.94.132.48": (None, {"tag:server", "tag:factory-funnel"}),
    "100.106.184.73": (None, {"tag:server"}),
    "100.91.55.91": (None, {"tag:gateway"}),
    "100.117.220.119": (owner, set()),
    "100.120.5.114": (owner, set()),
    "100.81.115.63": (owner, set()),  # phone: operator, not a cache client
    "100.110.1.20": (guest, set()),
    # Synthetic ephemeral runner, owned by its tag rather than the OAuth creator.
    "100.64.0.2": (None, {"tag:github-deploy"}),
}


def resolve(selector):
    if selector in nodes:
        return {selector}
    if selector in {owner, guest}:
        return {ip for ip, (user, _) in nodes.items() if user == selector}
    if selector in policy.get("groups", {}):
        return set().union(*(resolve(user) for user in policy["groups"][selector]))
    if selector in policy.get("hosts", {}):
        return resolve(policy["hosts"][selector])
    if selector.startswith("tag:") and selector in policy["tagOwners"]:
        return {ip for ip, (_, tags) in nodes.items() if selector in tags}
    raise AssertionError(f"Unsupported selector: {selector}")


assert not policy.get("acls"), "Legacy ACLs could bypass grants"
assert policy["ssh"] == [], "Only key-authenticated OpenSSH is intended"
assert policy["nodeAttrs"] == [], "No public Funnel capability is intended"
assert policy["groups"]["group:operators"] == [owner]
compiled = []
for grant in policy["grants"]:
    assert set(grant) == {"src", "dst", "ip"}, "Review new grant features explicitly"
    sources = set().union(*(resolve(s) for s in grant["src"]))
    destinations = set().union(*(resolve(d) for d in grant["dst"]))
    assert sources and destinations
    for permission in grant["ip"]:
        match = re.fullmatch(r"(tcp|udp):([0-9]+)", permission)
        assert match, f"Only individual TCP/UDP ports are permitted: {permission}"
        assert 1 <= int(match[2]) <= 65535
    compiled.append((sources, destinations, set(grant["ip"])))


def allows(source, destination, permission):
    return any(source in src and destination in dst and permission in ports
               for src, dst, ports in compiled)


checks = 0
for case in policy["tests"]:
    assert set(case) <= {"src", "proto", "accept", "deny"}
    protocol = case.get("proto", "tcp")
    assert protocol in {"tcp", "udp"}
    for expectation in ("accept", "deny"):
        for endpoint in case.get(expectation, []):
            destination, port = endpoint.rsplit(":", 1)
            for src in resolve(case["src"]):
                for dst in resolve(destination):
                    actual = allows(src, dst, f"{protocol}:{port}")
                    assert actual == (expectation == "accept"), (
                        f"Expected {expectation}: {src} -> {dst} {protocol}/{port}")
                    checks += 1

# Future/unlisted member nodes get no permissions just by joining. Operator
# membership also must not confer cache access on phones or other new devices.
assert not allows("100.64.0.1", "100.106.184.73", "tcp:443")
assert not allows("100.81.115.63", "100.94.132.48", "tcp:5000")
for src, dst, ports in compiled:
    for ip in src | dst:
        assert ipaddress.ip_address(ip).version == 4
# Check the runner's COMPLETE permission set, including future grants that
# might accidentally grant all tagged nodes application access.
ci_permissions = {(destination, port) for src, dst, ports in compiled
                  if "100.64.0.2" in src for destination in dst for port in ports}
deployment_targets = json.loads(Path(sys.argv[2]).read_text())
assert ci_permissions == {(address, "tcp:22") for address in deployment_targets.values()}
print(f"Passed {checks + 3} access checks and default-deny structural checks")
