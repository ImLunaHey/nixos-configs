import importlib.util
import os
import pathlib
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts/check-conventional-commits.py"
spec = importlib.util.spec_from_file_location("commit_policy", SCRIPT)
policy = importlib.util.module_from_spec(spec)
spec.loader.exec_module(policy)


class Headers(unittest.TestCase):
    def test_conventional_headers_and_breaking_changes(self):
        for title in (
            "ci: enforce conventions", "fix(nova): restore access",
            "feat!: remove legacy protocol", "refactor(api/v2)!: change response",
            "revert: undo the last change", "docs: describe café setup",
        ):
            with self.subTest(title=title):
                self.assertIsNone(policy.header_error(title))

    def test_rejects_untyped_empty_multiline_and_control_subjects(self):
        for title in (
            "Retire offline hosts", "Fix: typo", "feature: unsupported type",
            "fix:", "fix: ", "fix:  extra space", "fix: trailing ",
            "fix(): empty scope", "fix(two words): space", " fix: leading",
            "fix: first\nsecond", "fix: first\rsecond", "fix: tab\there",
            'Revert "fix: prior change"', "Merge branch main", "fixup! fix: typo",
        ):
            with self.subTest(title=title):
                self.assertIsNotNone(policy.header_error(title))

    def test_body_and_breaking_footer(self):
        self.assertIsNone(policy.message_error(
            "feat(api)!: change response\n\nDetails.\n\nBREAKING CHANGE: new response.\n"
        ))
        self.assertIsNotNone(policy.message_error("fix: header\nBody without a blank line"))


class Repository(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.repo = pathlib.Path(self.temp.name)
        self.git("init", "-q", "-b", "main")
        self.git("config", "user.name", "Test")
        self.git("config", "user.email", "test@example.invalid")
        self.git("config", "commit.gpgsign", "false")
        self.git("config", "core.hooksPath", str(self.repo / "hooks"))
        self.git("commit", "--allow-empty", "-qm", "Legacy baseline")
        self.base = self.git("rev-parse", "HEAD").strip()

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.repo, text=True)

    def check(self, title="ci: enforce policy"):
        return subprocess.run([
            "python3", str(SCRIPT), "--pr-title=" + title,
            "--base=" + self.base, "--head=" + self.git("rev-parse", "HEAD").strip(),
        ], cwd=self.repo, text=True, capture_output=True)

    def test_checks_earlier_commits_not_only_tip_and_excludes_base(self):
        self.git("commit", "--allow-empty", "-qm", "fix: first valid change")
        self.assertEqual(self.check().returncode, 0)
        self.git("commit", "--allow-empty", "-qm", "Bad intermediate commit")
        bad = self.git("rev-parse", "HEAD").strip()
        self.git("commit", "--allow-empty", "-qm", "docs: valid tip")
        result = self.check()
        self.assertEqual(result.returncode, 1)
        self.assertIn(bad[:12], result.stderr)
        self.assertNotIn(self.base[:12], result.stderr)

    def test_title_is_checked_even_when_all_commits_pass(self):
        self.git("commit", "--allow-empty", "-qm", "fix: valid commit")
        self.assertEqual(self.check("Invalid title").returncode, 1)
        self.assertEqual(self.check("fix: valid title").returncode, 0)

    def test_default_merge_commits_are_not_exempt(self):
        self.git("checkout", "-qb", "feature")
        self.git("commit", "--allow-empty", "-qm", "feat: feature change")
        self.git("checkout", "-q", "main")
        self.git("commit", "--allow-empty", "-qm", "fix: main change")
        self.git("merge", "--no-ff", "feature", "-m", "Merge feature")
        self.assertEqual(self.check().returncode, 1)

    def test_title_shell_metacharacters_are_data(self):
        self.git("commit", "--allow-empty", "-qm", "fix: valid commit")
        self.assertEqual(self.check("fix: $(touch injected)").returncode, 0)
        self.assertFalse((self.repo / "injected").exists())

    def test_commit_hook_blocks_invalid_messages_and_allows_valid(self):
        (self.repo / "scripts").mkdir()
        (self.repo / "hooks").mkdir()
        shutil.copy(SCRIPT, self.repo / "scripts" / SCRIPT.name)
        hook = self.repo / "hooks/commit-msg"
        shutil.copy(ROOT / ".githooks/commit-msg", hook)
        hook.chmod(0o755)
        bad = subprocess.run(
            ["git", "commit", "--allow-empty", "-m", "Unconventional"],
            cwd=self.repo, text=True, capture_output=True,
        )
        self.assertNotEqual(bad.returncode, 0)
        self.assertEqual(self.git("rev-parse", "HEAD").strip(), self.base)
        self.git("commit", "--allow-empty", "-qm", "test: valid message")

    def test_bad_revision_fails_closed(self):
        result = subprocess.run([
            "python3", str(SCRIPT), "--pr-title=fix: title", "--base=--all",
            "--head=" + self.base,
        ], cwd=self.repo, text=True, capture_output=True)
        self.assertEqual(result.returncode, 1)
        self.assertIn("full Git commit SHAs", result.stderr)


if __name__ == "__main__":
    unittest.main()
