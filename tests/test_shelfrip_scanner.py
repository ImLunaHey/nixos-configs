"""Run the source-built scanner through ShelfRip using upstream DVD metadata.

Set SHELFRIP_PACKAGE, THEDISCDB_SCAN_PACKAGE and THEDISCDB_SCAN_SOURCE.
The test reads metadata fixtures only; it needs no drive and uploads nothing.
"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


@unittest.skipUnless(all(os.environ.get(key) for key in (
    "SHELFRIP_PACKAGE", "THEDISCDB_SCAN_PACKAGE", "THEDISCDB_SCAN_SOURCE")),
    "set the ShelfRip/scanner package and scanner source paths")
class ScannerIntegration(unittest.TestCase):
    def test_real_scanner_manifest_and_failure_cleanup(self):
        scanner = Path(os.environ["THEDISCDB_SCAN_PACKAGE"]) / "bin/thediscdb-scan"
        fixture = Path(os.environ["THEDISCDB_SCAN_SOURCE"]) / "code/TheDiscDb.OpticalDiscParsers.Tests/fixtures/DVD-B"
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            disc = root / "disc"
            shutil.copytree(fixture, disc / "VIDEO_TS")
            output = root / "output"
            output.mkdir()
            missing = root / "missing-disc"
            failed = root / "failed"
            failed.mkdir()
            env = {**os.environ, "HOME": directory, "SHELFRIP_DATA": str(root / "state"),
                   "PYTHONPATH": str(Path(os.environ["SHELFRIP_PACKAGE"]) / "lib/shelfrip"),
                   "PATH": str(scanner.parent) + ":" + os.environ["PATH"]}
            # Exercise discovery, exact scanner arguments, process supervision,
            # JSON validation, publication and failure cleanup in ShelfRip itself.
            result = subprocess.run([sys.executable, "-c", '''
import sys
from pathlib import Path
import rip_all
scanner = rip_all.disc_scanner({})
assert scanner, "scanner not discovered on service PATH"
rip_all.scan_manifest(scanner, sys.argv[1], Path(sys.argv[2]), "fixture-disc")
rip_all.scan_manifest(scanner, sys.argv[3], Path(sys.argv[4]), "missing-disc")
assert not rip_all.PROCS
''', str(disc), str(output), str(missing), str(failed)],
                env=env, capture_output=True, text=True, timeout=60)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            manifest = json.loads((output / "disc.odm.json").read_text())
            self.assertEqual(manifest["disc"]["format"], "dvd")
            self.assertTrue(manifest["disc"]["titles"])
            self.assertEqual(list(failed.iterdir()), [])
            self.assertEqual([p.name for p in output.iterdir()], ["disc.odm.json"])
