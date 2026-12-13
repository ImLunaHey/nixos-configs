"""Exercise the signed SSH protocol without Nix, root or a phone."""
import base64
import hashlib
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
import socket
import subprocess
import tempfile
import threading
import unittest
from unittest.mock import patch

spec = spec_from_file_location("activate", Path(__file__).parents[1] / "phones/oriole/activate.py")
switch = module_from_spec(spec)
spec.loader.exec_module(switch)
OLD = Path("/nix/store/" + "a" * 32 + "-nixos-system-oriole-old")
NEW = Path("/nix/store/" + "b" * 32 + "-nixos-system-oriole-new")


class Activation(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.root = Path(td.name).resolve()
        self.key = self.root / "key"
        subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", self.key], check=True)
        self.signers = self.root / "signers"
        self.signers.write_text("oriole " + self.key.with_suffix(".pub").read_text())
        self.operations = []

    def request(self, *, data=b"data", sent=b"data", target=NEW, replay=False):
        def run(*args, **kwargs):
            if args[0] == "ssh-keygen":
                cmd = [self.signers if a == "/deploy-signers" else a for a in args]
                subprocess.run(cmd, check=True, capture_output=True, **kwargs)
            else:
                self.operations.append((args, kwargs["stdin"].read()))

        def client():
            with peer:
                challenge = peer.recv(512).split()[0].decode()
                digest = hashlib.sha256(data).hexdigest()
                line = f"{challenge} switch {target} {len(data)} {digest}\n".encode()
                sig = subprocess.check_output(["ssh-keygen", "-Y", "sign", "-f", self.key,
                                               "-n", "oriole-switch-v1"], input=line,
                                              stderr=subprocess.DEVNULL)
                if replay:
                    line = b"0" * 64 + line[64:]
                peer.sendall(line + base64.b64encode(sig) + b"\n" + sent)

        server, peer = socket.socketpair()
        worker = threading.Thread(target=client)
        worker.start()
        self.addCleanup(worker.join)
        with server, patch.multiple(switch, CURRENT=OLD, BUSY=self.root / "busy",
                                    health=lambda _: None, run=run,
                                    activate=lambda *paths: self.operations.append(paths)):
            with patch.object(tempfile, "NamedTemporaryFile", self.temp_named), \
                 patch.object(tempfile, "TemporaryFile", self.temp_anon):
                return switch.transaction(server)

    temp_named = staticmethod(lambda *, dir, create=tempfile.NamedTemporaryFile: create())
    temp_anon = staticmethod(lambda *, dir, create=tempfile.TemporaryFile: create())

    def test_signed_switch(self):
        self.assertEqual(self.request(), str(NEW))
        self.assertEqual(self.operations, [(("nix-store", "--import"), b"data"), (OLD, NEW)])

    def test_rejection_before_import(self):
        for params in (dict(sent=b"fake"), dict(sent=b"dat"), dict(sent=b"data!"),
                       dict(replay=True), dict(target="/tmp/not-a-system")):
            with self.subTest(params=params), self.assertRaises(ValueError):
                self.request(**params)
        self.assertEqual(self.operations, [])

    def test_failed_activation_restores_previous(self):
        old = self.root / OLD.name
        new = self.root / NEW.name
        for path in (old, new):
            (path / "bin").mkdir(parents=True)
            (path / "bin/switch-to-configuration").touch()
            (path / "oriole-abi").write_text("test")
        with patch.object(switch, "SYSTEM") as pattern, patch.object(switch, "run"), \
             patch.object(switch, "switch", side_effect=[RuntimeError("failed"), None]) as apply, \
             patch.object(switch, "publish") as publish:
            pattern.fullmatch.return_value = True
            with self.assertRaises(RuntimeError):
                switch.activate(old, new)
            self.assertEqual([call.args[0] for call in apply.call_args_list], [new, old])
            publish.assert_called_once_with("active", old)


if __name__ == "__main__":
    unittest.main()
