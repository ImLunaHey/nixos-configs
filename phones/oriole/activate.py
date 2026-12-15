"""One paired deployment at a time. SSH stays unprivileged."""
import base64
import hashlib
import os
from pathlib import Path
import re
import secrets
import shutil
import socket
import subprocess
import sys
import tempfile

SOCKET = Path("/run/oriole-switch.sock")
STATE = Path("/oriole-state/system")
CURRENT = Path("/run/current-system")
PROFILE = Path("/nix/var/nix/profiles/system")
BUSY = Path("/run/oriole-activating")
LIMIT = 256 * 1024 * 1024
SYSTEM = re.compile(r"/nix/store/[a-z0-9]{32}-nixos-system-oriole-[a-zA-Z0-9.-]+")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def run(*args, **kwargs):
    subprocess.run(args, check=True, **kwargs)


def relay():
    with socket.socket(socket.AF_UNIX) as conn:
        conn.connect(str(SOCKET))
        stream = conn.makefile("rb")
        print(stream.readline(512).decode().strip(), flush=True)
        while chunk := sys.stdin.buffer.read(65536):
            conn.sendall(chunk)
        conn.shutdown(socket.SHUT_WR)
        result = stream.readline(512).decode().strip()
        print(result, flush=True)
        return 0 if result.startswith("OK ") else 1


def publish(name, path):
    with tempfile.NamedTemporaryFile(dir=STATE, delete=False, mode="w") as f:
        print(path, file=f)
        f.flush()
        os.fsync(f.fileno())
    os.replace(f.name, STATE / name)
    os.sync()


def health(path):
    require(CURRENT.resolve() == path and PROFILE.resolve() == path, "profile mismatch")
    run("systemctl", "is-active", "--quiet", "oriole-ui.service")
    run("systemctl", "is-active", "--quiet", "oriole-check.service")
    run("systemctl", "is-active", "--quiet", "nix-daemon.socket")
    run("nix-store", "--store", "daemon", "--query", "--hash", str(path))


def switch(path):
    # The service is independent of the SSH session. Keep its fixed PATH
    # and do not create an additional transient systemd-run unit.
    run("nixos-rebuild", "switch", "--offline", "--store-path", str(path),
        env={**os.environ, "NIXOS_REBUILD_NO_SYSTEMD_RUN": "1"})
    health(path)


def activate(old, target):
    require(SYSTEM.fullmatch(str(target)) and target.resolve() == target, "invalid generation")
    require((target / "oriole-abi").read_bytes() == (old / "oriole-abi").read_bytes(),
            "different bootstrap, refusing switch")
    require((target / "bin/switch-to-configuration").is_file(), "missing activation")
    run("nix-store", "--query", "--requisites", str(target), stdout=subprocess.DEVNULL)
    if old == target:
        return
    try:
        switch(target)
        publish("previous", old)
        publish("active", target)
    except Exception:
        print("Activation failed, restoring previous generation", file=sys.stderr)
        switch(old)
        publish("active", old)
        raise


def transaction(conn):
    old = CURRENT.resolve()
    health(old)
    challenge = secrets.token_hex(32)
    conn.sendall(f"{challenge} {old}\n".encode())
    stream = conn.makefile("rb")
    line = stream.readline(512)
    nonce, action, target, size, digest = line.decode("ascii").strip().split()
    require(nonce == challenge and line.endswith(b"\n"), "invalid challenge")
    count = int(size)
    require(0 <= count <= LIMIT, "transfer too large")
    require((action == "switch" and SYSTEM.fullmatch(target))
            or (action == "rollback" and target == "-" and not count), "invalid operation")
    signature = base64.b64decode(stream.readline(2048).strip(), validate=True)
    with tempfile.NamedTemporaryFile(dir="/run") as sig:
        sig.write(signature)
        sig.flush()
        run("ssh-keygen", "-Y", "verify", "-f", "/deploy-signers", "-I", "oriole",
            "-n", "oriole-switch-v1", "-s", sig.name, input=line)
    # Never parse an export or invoke the store until both checks pass.
    with tempfile.TemporaryFile(dir="/run") as bundle:
        h = hashlib.sha256()
        while count:
            chunk = stream.read(min(65536, count))
            require(chunk, "incomplete transfer")
            h.update(chunk)
            bundle.write(chunk)
            count -= len(chunk)
        require(h.hexdigest() == digest and not stream.read(1), "export mismatch")
        if action == "rollback":
            target = (STATE / "previous").read_text().strip()
        with BUSY.open("x"):
            try:
                if bundle.tell():
                    bundle.seek(0)
                    run("nix-store", "--import", stdin=bundle, stdout=subprocess.DEVNULL)
                activate(old, Path(target))
            finally:
                BUSY.unlink()
    return target


def serve():
    current = CURRENT.resolve()
    require(os.getuid() == 0 and SYSTEM.fullmatch(str(current)), "invalid system")
    require(Path("/run/oriole-online").is_file() and (STATE / "machine-id").is_file()
            and os.stat("/nix").st_dev == STATE.stat().st_dev != os.stat("/").st_dev,
            "permanent storage unavailable")
    if PROFILE.resolve() != current:
        run("nix-env", "--profile", str(PROFILE), "--set", str(current))
    # Retain the original bootable seed independently of the system profile.
    seed = Path(os.readlink(STATE / "stage-2")).parent
    root = Path("/nix/var/nix/gcroots/oriole-seed")
    if not root.is_symlink():
        root.symlink_to(seed)
    require(root.resolve() == seed, "invalid seed root")
    health(current)
    (STATE / "booting").unlink(missing_ok=True)
    os.sync()
    SOCKET.unlink(missing_ok=True)
    with socket.socket(socket.AF_UNIX) as listener:
        listener.bind(str(SOCKET))
        os.chown(SOCKET, 0, 1000)
        SOCKET.chmod(0o660)
        listener.listen(1)
        print("Oriole switch ready", current)
        while True:
            conn, _ = listener.accept()
            with conn:
                conn.settimeout(90)
                try:
                    reply = "OK " + transaction(conn)
                except Exception as exc:
                    print("Switch rejected:", exc, file=sys.stderr)
                    reply = "ERROR switch rejected, inspect oriole-switch.service"
                try:
                    conn.sendall((reply + "\n").encode())
                except OSError:
                    pass


if __name__ == "__main__":
    if sys.argv[1:] == ["client"]:
        sys.exit(relay())
    if sys.argv[1:] == ["serve"]:
        serve()
    sys.exit(1)
