#!/usr/bin/env bash
# Configures git to use the .githooks/ directory for this repo.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

command -v python3 >/dev/null || { echo "Python 3 is required for commit validation." >&2; exit 1; }
git -C "$REPO_ROOT" config core.hooksPath .githooks
chmod +x "$REPO_ROOT/.githooks/pre-commit" "$REPO_ROOT/.githooks/commit-msg"

echo "Git hooks installed: regenerate README.md and require Conventional Commit messages."
