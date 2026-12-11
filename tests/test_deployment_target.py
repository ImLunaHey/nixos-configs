"""Validate the boundary between repository variables and deployment SSH."""
import importlib.util
from pathlib import Path
import unittest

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


if __name__ == "__main__":
    unittest.main()
