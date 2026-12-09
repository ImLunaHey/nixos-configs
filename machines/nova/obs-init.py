"""Seed private OBS remote-control settings once, preserving subsequent UI edits."""

import json
import os
from pathlib import Path
import secrets

os.umask(0o077)
config_dir = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))


def create_once(path, contents):
    path.parent.mkdir(parents=True, exist_ok=True)
    try:
        with path.open("x") as output:
            output.write(contents)
    except FileExistsError:
        pass


create_once(
    config_dir / "obs-studio/plugin_config/obs-websocket/config.json",
    json.dumps(
        {
            "first_load": False,
            "server_enabled": True,
            "server_port": 4455,
            "auth_required": True,
            "server_password": secrets.token_urlsafe(24),
            "alerts_enabled": False,
        },
        indent=2,
    ) + "\n",
)

create_once(
    config_dir / "wayvnc/config",
    "address=0.0.0.0\n"
    "port=5900\n"
    "enable_auth=true\n"
    "username=obs\n"
    f"password={secrets.token_urlsafe(24)}\n"
    "use_relative_paths=true\n"
    "rsa_private_key_file=rsa.pem\n",
)
