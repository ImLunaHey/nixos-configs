"""Check the evaluated service groups against connected optical device permissions.

Set SHELFRIP_SERVICE_GROUPS to the JSON result of evaluating
nixosConfigurations.lake.config.systemd.services.shelfrip.serviceConfig.SupplementaryGroups.
Requires passwordless sudo for setpriv. Device nodes are never opened or changed.
"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import unittest


@unittest.skipUnless(os.environ.get("SHELFRIP_SERVICE_GROUPS"), "set evaluated service-group JSON")
class OpticalAccess(unittest.TestCase):
    def test_optical_access_without_disk_access(self):
        groups = json.loads(Path(os.environ["SHELFRIP_SERVICE_GROUPS"]).read_text())
        self.assertIn("cdrom", groups)
        self.assertNotIn("disk", groups)
        optical = []
        disks = []
        for node in Path("/sys/class/scsi_generic").glob("sg*"):
            kind = (node / "device/type").read_text().strip()
            if kind == "5":
                optical.append("/dev/" + node.name)
                optical.extend("/dev/" + block.name for block in (node / "device/block").iterdir())
            elif kind == "0":
                disks.append("/dev/" + node.name)
        if not optical:
            self.skipTest("no connected optical drive")
        result = subprocess.run([
            "sudo", "-n", shutil.which("setpriv"), "--reuid=shelfrip", "--regid=shelfrip",
            "--groups=" + ",".join(groups), sys.executable, "-c",
            'import json, os, sys; print(json.dumps({p: os.access(p, os.R_OK | os.W_OK) for p in sys.argv[1:]}))',
            *optical, *disks], check=True, capture_output=True, text=True)
        access = json.loads(result.stdout)
        for path in optical:
            self.assertTrue(access[path], f"service groups must allow optical access: {path}")
        for path in disks:
            self.assertFalse(access[path], f"service must not gain ordinary disk access: {path}")
