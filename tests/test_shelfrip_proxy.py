"""Check evaluated routing and exercise the generated Lake relay with real Caddy.

Set SHELFRIP_PROXY_TOPOLOGY to JSON from tests/shelfrip-proxy-config.nix and CADDY
 to the Caddy executable. No deployment, DNS changes or certificates are needed.
"""
import http.client
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import threading
import time
import unittest


@unittest.skipUnless(os.environ.get("SHELFRIP_PROXY_TOPOLOGY") and os.environ.get("CADDY"),
                     "set evaluated topology and CADDY paths")
class ShelfRipProxy(unittest.TestCase):
    def test_routing_and_relay_access(self):
        config = json.loads(Path(os.environ["SHELFRIP_PROXY_TOPOLOGY"]).read_text())
        self.assertFalse(config["lakeCaddyEnabled"], "Lake must not claim HTTPS port 443")
        self.assertFalse(config["lakeCloudflareSecret"])
        self.assertEqual(config["origin"], "https://shelfrip.flaked.org")
        self.assertIn(f'reverse_proxy {config["lakeAddress"]}:8787', config["novaVhost"])
        self.assertIn("dns cloudflare", config["novaVhost"])
        self.assertEqual(config["cloudflareAddress"], "100.106.184.73")
        dns = next(item for item in config["privateDNS"] if item["domain"] == "shelfrip.flaked.org")
        self.assertEqual(dns["address"], config["novaAddress"])
        self.assertNotIn("header_up", config["novaVhost"])

        class Backend(BaseHTTPRequestHandler):
            def do_POST(self):
                self.rfile.read(int(self.headers.get("Content-Length", 0)))
                self.send_response(200)
                self.end_headers()
                self.wfile.write(json.dumps({"host": self.headers["Host"],
                                             "origin": self.headers["Origin"]}).encode())
            def log_message(self, *args):
                pass

        backend = ThreadingHTTPServer(("127.0.0.1", 0), Backend)
        worker = threading.Thread(target=backend.serve_forever, daemon=True)
        worker.start()
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        try:
            with tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                text = Path(config["relayConfig"]).read_text()
                self.assertIn("auto_https off", text)
                self.assertIn(f'@denied not remote_ip {config["novaAddress"]}', text)
                # Preserve all routing logic; replace only addresses and ports
                # so the evaluated configuration can run on a local loopback.
                text = text.replace(config["lakeAddress"], "127.0.0.1")
                text = text.replace(config["novaAddress"], "127.0.0.2")
                text = text.replace("127.0.0.1:8765", f"127.0.0.1:{backend.server_port}")
                text = text.replace("http://:8787", f"http://:{port}")
                path = root / "Caddyfile"
                path.write_text(text)
                with (root / "caddy.log").open("w+") as log:
                    process = subprocess.Popen([os.environ["CADDY"], "run", "--config", str(path),
                                                "--adapter", "caddyfile"],
                                               env={**os.environ, "HOME": directory}, stdout=log, stderr=log)
                    try:
                        for _ in range(100):
                            if process.poll() is not None:
                                log.seek(0)
                                self.fail(log.read())
                            try:
                                with socket.create_connection(("127.0.0.1", port), timeout=0.1):
                                    break
                            except OSError:
                                time.sleep(0.05)
                        else:
                            self.fail("relay did not start")

                        def request(source):
                            connection = http.client.HTTPConnection("127.0.0.1", port, timeout=5,
                                                                    source_address=(source, 0))
                            try:
                                connection.request("POST", "/api/scan", body=b"{}", headers={
                                    "Host": "shelfrip.flaked.org", "Origin": config["origin"],
                                    "X-Forwarded-For": "127.0.0.2"})
                                response = connection.getresponse()
                                return response.status, response.read()
                            finally:
                                connection.close()

                        status, body = request("127.0.0.2")
                        self.assertEqual(status, 200)
                        self.assertEqual(json.loads(body), {"host": "shelfrip.flaked.org", "origin": config["origin"]})
                        self.assertEqual(request("127.0.0.1")[0], 403,
                                         "untrusted peers must not bypass access with forwarded headers")
                    finally:
                        process.terminate()
                        try:
                            process.wait(timeout=10)
                        except subprocess.TimeoutExpired:
                            process.kill()
                            process.wait()
        finally:
            backend.shutdown()
            backend.server_close()
            worker.join()
