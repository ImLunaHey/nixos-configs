"""Smoke-test the installed package, including reverse-proxy access checks.

SHELFRIP_PACKAGE=/path/to/package python -m unittest discover -s tests -p test_shelfrip.py
No media is ripped.
"""
import http.client
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time
import unittest


@unittest.skipUnless(os.environ.get("SHELFRIP_PACKAGE"), "set SHELFRIP_PACKAGE to the built package")
class ShelfRipPackage(unittest.TestCase):
    def test_headless_server(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            cfg = {
                "output_root": str(root / "rips"),
                "plex_library_root": str(root / "media"),
                "auto_rip": False, "auto_file": False,
                "tray_icon": False, "app_window": False,
                # Prevent invoking any hardware tools available on the test host.
                "makemkvcon_path": str(root / "no-makemkv"),
            }
            (root / "config.json").write_text(json.dumps(cfg))
            with socket.socket() as sock:
                sock.bind(("127.0.0.1", 0))
                port = sock.getsockname()[1]
            env = {**os.environ, "HOME": directory, "SHELFRIP_DATA": directory,
                   "SHELFRIP_EXTERNAL_ORIGIN": "https://shelfrip.flaked.org"}
            with (root / "stdout.log").open("w+") as log:
                process = subprocess.Popen(
                    [str(Path(os.environ["SHELFRIP_PACKAGE"]) / "bin/shelfrip"),
                     "--background", f"--port={port}"], env=env, stdout=log, stderr=log)
                try:
                    for _ in range(100):
                        if process.poll() is not None:
                            log.seek(0)
                            self.fail(log.read())
                        try:
                            with socket.create_connection(("127.0.0.1", port), timeout=0.2):
                                break
                        except OSError:
                            time.sleep(0.1)
                    else:
                        self.fail("packaged server did not start")

                    def request(host, method="GET", origin=None):
                        connection = http.client.HTTPConnection("127.0.0.1", port, timeout=10)
                        try:
                            headers = {"Host": host}
                            if origin:
                                headers["Origin"] = origin
                            connection.request(method, "/" if method == "GET" else "/api/scan",
                                               body=None if method == "GET" else b'{"folder":""}',
                                               headers=headers)
                            response = connection.getresponse()
                            return response.status, response.read()
                        finally:
                            connection.close()

                    status, page = request("shelfrip.flaked.org")
                    self.assertEqual(status, 200)
                    self.assertIn(b"<html", page.lower())
                    self.assertEqual(request("evil.example")[0], 403)
                    self.assertEqual(request("100.94.132.48:8787")[0], 403)
                    self.assertEqual(request("shelfrip.flaked.org", "POST", "http://shelfrip.flaked.org")[0], 403)
                    self.assertEqual(request("shelfrip.flaked.org", "POST", "https://evil.example")[0], 403)
                    self.assertEqual(request("shelfrip.flaked.org", "POST", env["SHELFRIP_EXTERNAL_ORIGIN"])[0], 200)
                    # Starting with an existing config must preserve its safe defaults.
                    saved = json.loads((root / "config.json").read_text())
                    self.assertFalse(saved["auto_rip"])
                    self.assertFalse(saved["auto_file"])
                finally:
                    process.terminate()
                    try:
                        process.wait(timeout=15)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait()
                        self.fail("packaged server did not stop on SIGTERM")
                self.assertEqual(process.returncode, 0)
