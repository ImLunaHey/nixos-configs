"""Test runtime licence installation with dummy keys, never deployment secrets."""
import importlib.util
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "machines/lake/configure-makemkv.py"
spec = importlib.util.spec_from_file_location("configure_makemkv", SCRIPT)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class MakeMKVLicense(unittest.TestCase):
    def test_install_replace_preserve_preferences_and_permissions(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            secret = root / "key"
            settings = root / ".MakeMKV/settings.conf"
            secret.write_text("TEST-FIRST-KEY\n")
            module.configure(secret, settings)
            self.assertEqual(settings.read_text(), 'app_Key = "TEST-FIRST-KEY"\n')
            settings.write_text(settings.read_text() + 'dvd_MinimumTitleLength = "120"\napp_Key = "OLD-DUPLICATE"\n')
            settings.chmod(0o644)
            secret.write_text("TEST-REPLACEMENT-KEY")
            module.configure(secret, settings)
            self.assertEqual(settings.read_text(), 'dvd_MinimumTitleLength = "120"\napp_Key = "TEST-REPLACEMENT-KEY"\n')
            self.assertEqual(stat.S_IMODE(settings.stat().st_mode), 0o600)
            self.assertEqual(stat.S_IMODE(settings.parent.stat().st_mode), 0o700)
            self.assertEqual(list(settings.parent.iterdir()), [settings])

    def test_invalid_secret_keeps_settings_and_is_not_logged(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            secret = root / "key"
            settings = root / "settings.conf"
            settings.write_text('app_Key = "PREVIOUS-TEST-KEY"\n')
            for invalid in ('BAD-TEST-KEY\nINJECTED', 'BAD-TEST-KEY"', '', '\\BAD-TEST-KEY'):
                secret.write_text(invalid)
                result = subprocess.run([sys.executable, str(SCRIPT), str(secret), str(settings)],
                                        capture_output=True, text=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertNotIn('BAD-TEST-KEY', result.stdout + result.stderr)
                self.assertEqual(settings.read_text(), 'app_Key = "PREVIOUS-TEST-KEY"\n')
