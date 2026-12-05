"""Install the runtime MakeMKV licence without logging it or resetting preferences."""
import os
from pathlib import Path
import re
import sys
import tempfile


def configure(secret_path: Path, settings_path: Path) -> None:
    key = secret_path.read_text().strip()
    if not key or any(char in key for char in '\r\n"\\') or not key.isascii():
        raise ValueError("MakeMKV licence must be a single non-empty ASCII key")
    settings_path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    settings_path.parent.chmod(0o700)
    old = settings_path.read_text() if settings_path.exists() else ""
    lines = [line for line in old.splitlines() if not re.match(r"^\s*app_Key\s*=", line)]
    lines.append(f'app_Key = "{key}"')
    fd, temporary = tempfile.mkstemp(dir=settings_path.parent, prefix=".settings-")
    try:
        with os.fdopen(fd, "w") as output:
            output.write("\n".join(lines) + "\n")
        os.replace(temporary, settings_path)
    finally:
        Path(temporary).unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        configure(Path(sys.argv[1]), Path(sys.argv[2]))
    except (OSError, UnicodeError, ValueError):
        # Do not include exceptions that could contain secret input.
        sys.exit("Could not install the MakeMKV licence; check the secret and settings permissions.")
