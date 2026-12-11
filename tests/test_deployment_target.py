"""Validate the boundary between repository variables and deployment SSH."""
import importlib.util
from pathlib import Path
import unittest
import json
from unittest.mock import patch

spec = importlib.util.spec_from_file_location(
    "deployment_target", Path(__file__).resolve().parent.parent / "scripts/check-deployment-target.py"
)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class DeploymentTargetTests(unittest.TestCase):
    def test_reviewed_linux_hosts(self):
        expected = {
            "tower": "100.75.169.97", "lake": "100.94.132.48",
            "nova": "100.106.184.73", "gateway": "100.91.55.91",
        }
        self.assertEqual(module.TARGETS, expected)
        for host, address in expected.items():
            with self.subTest(host=host):
                module.validate_target(host, f"luna@{address}")

    def test_unreviewed_or_mismatched_targets(self):
        for host, target in [
            ("lake", "root@100.94.132.48"),
            ("lake", "luna@100.106.184.73"),
            ("lake", "luna@100.64.0.99"),
            ("lake", "luna@10.0.0.46"),
            ("lake", "luna@lake"),
            ("gateway", "luna@23.150.68.231"),
            ("pulsar", "xo@100.117.220.119"),
            ("comet", "luna@100.120.5.114"),
            ("unknown", "luna@100.94.132.48"),
            ("lake", "luna@100.94.132.48; true"),
            ("lake", "-oProxyCommand=sh"),
            ("lake", "luna@100.94.132.48\n"),
        ]:
            with self.subTest(host=host, target=target):
                with self.assertRaises(ValueError):
                    module.validate_target(host, target)

    def test_target_list(self):
        targets = [{"host": "lake", "target": "luna@100.94.132.48"}]
        self.assertEqual(module.validate_targets(json.dumps(targets)), targets)
        for value in [[], {}, None, [None], [{"host": "lake"}],
                      targets * 2, [{"host": [], "target": "luna@100.94.132.48"}],
                      [{"host": "lake", "target": None}],
                      [{"host": "lake", "target": "luna@10.0.0.46"}]]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                module.validate_targets(json.dumps(value))

    def test_no_ssh_over_public_route(self):
        targets = module.validate_targets('[{"host":"lake","target":"luna@100.94.132.48"}]')
        with patch.object(module.subprocess, "check_output", return_value=b'[{"dev":"eth0"}]'), \
             patch.object(module.subprocess, "run") as ssh:
            with self.assertRaises(RuntimeError):
                module.probe_targets(targets)
            ssh.assert_not_called()

    def test_policy_host_checked_when_not_deploying_lake(self):
        targets = module.validate_targets('[{"host":"tower","target":"luna@100.75.169.97"}]')
        with patch.object(module.subprocess, "check_output", return_value=b'[{"dev":"tailscale0"}]'), \
             patch.object(module.subprocess, "run") as ssh:
            ssh.return_value.returncode = 0
            module.probe_targets(targets)
            self.assertEqual({call.args[0][-2] for call in ssh.call_args_list},
                             {"luna@100.75.169.97", "luna@100.94.132.48"})


if __name__ == "__main__":
    unittest.main()
