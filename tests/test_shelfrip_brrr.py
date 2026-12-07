"""Test notification credential installation using dummy tokens only."""
import importlib.util
import json
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "machines/lake/configure-shelfrip-brrr.py"
spec = importlib.util.spec_from_file_location("configure_shelfrip_brrr", SCRIPT)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class ShelfRipBrrr(unittest.TestCase):
    def test_install_rotate_and_preserve_other_settings(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            secret, config = root / "token", root / "config.json"
            original = {"auto_rip": False, "auto_file": False,
                        "output_root": "/existing/rips", "phone_notify_url": "https://example.test/topic"}
            config.write_text(json.dumps({**original, "notifications": False}))
            for token in ("br_usr_TEST-first", "br_dev_TEST-replacement"):
                secret.write_text(token + "\n")
                config.chmod(0o644)
                module.configure(secret, config)
                self.assertEqual(json.loads(config.read_text()), {
                    **original, "notifications": True,
                    "brrr_notify_url": f"https://api.brrr.now/v1/{token}"})
                self.assertEqual(stat.S_IMODE(config.stat().st_mode), 0o600)
                self.assertEqual(set(root.iterdir()), {secret, config})

    def test_bad_inputs_preserve_config_and_do_not_leak(self):
        cases = [(token, '{"auto_rip": false}') for token in
                 ("", "send", "TEST-SECRET\ninjected", "https://example.test/TEST-SECRET")]
        cases += [("br_usr_TEST-SECRET", 'malformed TEST-SECRET'),
                  ("br_usr_TEST-SECRET", '[]')]
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            secret, config = root / "token", root / "config.json"
            for token, original in cases:
                with self.subTest(token=token, original=original):
                    secret.write_text(token)
                    config.write_text(original)
                    result = subprocess.run([sys.executable, str(SCRIPT), str(secret), str(config)],
                                            capture_output=True, text=True)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertNotIn("TEST-SECRET", result.stdout + result.stderr)
                    self.assertNotIn("Traceback", result.stderr)
                    self.assertEqual(config.read_text(), original)


if __name__ == "__main__":
    unittest.main()
