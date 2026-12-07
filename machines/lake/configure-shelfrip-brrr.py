"""Install brrr notifications from a runtime credential, preserving app settings."""
import json
import os
from pathlib import Path
import re
import sys
import tempfile


def configure(secret_path: Path, config_path: Path) -> None:
    token = secret_path.read_text().strip()
    if not re.fullmatch(r"[A-Za-z0-9_-]+", token) or token == "send":
        raise ValueError("Invalid brrr token")
    config = json.loads(config_path.read_text())
    config["brrr_notify_url"] = f"https://api.brrr.now/v1/{token}"
    config["notifications"] = True
    fd, temporary = tempfile.mkstemp(dir=config_path.parent, prefix=".brrr-config-")
    try:
        with os.fdopen(fd, "w") as output:
            json.dump(config, output, indent=2)
            output.write("\n")
        os.replace(temporary, config_path)
    finally:
        Path(temporary).unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        configure(Path(sys.argv[1]), Path(sys.argv[2]))
    except (OSError, UnicodeError, ValueError, TypeError):
        # JSON and decoding errors can contain credentials; never print them.
        sys.exit("Could not configure ShelfRip notifications; check the credential and config file.")
