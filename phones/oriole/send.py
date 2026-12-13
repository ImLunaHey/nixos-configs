"""Sign only local build results. Never send the deployment key to a builder."""
import base64
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

SYSTEM = re.compile(r"/nix/store/[a-z0-9]{32}-nixos-system-oriole-[a-zA-Z0-9.-]+")


def send(key, directory):
    target, size, digest = "-", 0, hashlib.sha256(b"").hexdigest()
    if directory:
        target = (directory / "target").read_text().strip()
        if not SYSTEM.fullmatch(target):
            raise ValueError("invalid local configuration path")
        bundle = directory / "bundle"
        size = bundle.stat().st_size
        if size > 256 * 1024 * 1024:
            raise ValueError("export exceeds 256 MiB")
        with bundle.open("rb") as f:
            h = hashlib.sha256()
            for block in iter(lambda: f.read(1024 * 1024), b""):
                h.update(block)
            digest = h.hexdigest()
    action = "switch" if directory else "rollback"
    with subprocess.Popen(["ssh-pixel", "oriole-switch"], stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE) as ssh:
        challenge = ssh.stdout.readline(512).decode().strip().split()
        if (len(challenge) != 2 or not re.fullmatch("[0-9a-f]{64}", challenge[0])
                or not SYSTEM.fullmatch(challenge[1])):
            raise ValueError("no valid challenge from the paired switch service")
        print(f"Active system {challenge[1]}", flush=True)
        line = f"{challenge[0]} {action} {target} {size} {digest}\n".encode()
        sig = subprocess.check_output(["ssh-keygen", "-Y", "sign", "-f", key,
                                       "-n", "oriole-switch-v1"], input=line)
        ssh.stdin.write(line + base64.b64encode(sig) + b"\n")
        if directory:
            with bundle.open("rb") as f:
                shutil.copyfileobj(f, ssh.stdin)
        ssh.stdin.close()
        reply = ssh.stdout.readline(512).decode().strip()
        print(reply, flush=True)
        if (ssh.wait() or not reply.startswith("OK ") or not SYSTEM.fullmatch(reply[3:])
                or (directory and reply[3:] != target)):
            raise SystemExit("Switch not confirmed. Check the running generation before retrying.")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Expected a build directory or --rollback")
    default = Path.home() / "Library/Application Support/android-nixos/ssh/oriole/deploy"
    send(Path(os.environ.get("ORIOLE_SIGNING_KEY", default)),
         None if sys.argv[1] == "--rollback" else Path(sys.argv[1]))
