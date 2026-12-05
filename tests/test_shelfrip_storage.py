"""Exercise the real storage helper with temporary files and simulated ZFS metadata."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "machines/lake/prepare-shelfrip-storage.sh"


@unittest.skipUnless(shutil.which("setfacl") and shutil.which("getfacl"), "requires acl tools")
class StoragePermissions(unittest.TestCase):
    def test_existing_ownership_inheritance_and_mount_guard(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            binaries = root / "bin"
            binaries.mkdir()
            # Only filesystem discovery/property changes are simulated. All file
            # creation and ACL operations use the real tools and filesystem.
            for name, script in {
                "findmnt": 'case "$*" in *FSTYPE*) echo "${TEST_FSTYPE:-zfs}";; *) echo storage/test;; esac',
                "zfs": 'if [ "$1" = get ]; then echo off; else printf "%s\\n" "$*" >> "$TEST_ZFS_LOG"; fi',
            }.items():
                path = binaries / name
                path.write_text("#!/bin/sh\n" + script + "\n")
                path.chmod(0o755)
            env = {**os.environ, "PATH": str(binaries) + ":" + os.environ["PATH"],
                   "TEST_ZFS_LOG": str(root / "zfs.log")}
            libraries = [root / name for name in ("movies", "shows", "music")]
            existing = libraries[1] / "Existing Show" / "Season 01"
            existing.mkdir(parents=True)
            episode = existing / "episode.mkv"
            episode.write_bytes(b"existing media")
            ownership = (episode.stat().st_uid, episode.stat().st_gid)
            outside = root / "unrelated"
            outside.mkdir()
            (libraries[1] / "link").symlink_to(outside, target_is_directory=True)
            uid = str(os.getuid())
            command = ["bash", str(SCRIPT), uid, str(root / "rips"), *map(str, libraries)]
            subprocess.run(command, env=env, check=True, capture_output=True)

            def acl(path):
                return subprocess.check_output(["getfacl", "-cpn", str(path)], text=True)

            self.assertEqual(ownership, (episode.stat().st_uid, episode.stat().st_gid))
            self.assertEqual(episode.read_bytes(), b"existing media")
            self.assertIn(f"user:{uid}:rw-", acl(episode))
            self.assertIn(f"default:user:{uid}:rwx", acl(existing))
            new_file = existing / "new.mkv"
            new_file.touch()
            self.assertIn(f"user:{uid}:rwx", acl(new_file))
            self.assertNotIn(f"user:{uid}:", acl(outside))
            self.assertIn("set acltype=posix storage/test", (root / "zfs.log").read_text())
            # A second run is harmless and retains content and owners.
            subprocess.run(command, env=env, check=True, capture_output=True)
            self.assertEqual(episode.read_bytes(), b"existing media")
            result = subprocess.run(["bash", str(SCRIPT), uid, str(root / "must-not-exist"),
                                     str(root / "other-library")],
                                    env={**env, "TEST_FSTYPE": "ext4"}, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse((root / "must-not-exist").exists())
            self.assertFalse((root / "other-library").exists())
