#!/usr/bin/env python3
"""Validate PR titles and every commit introduced by a pull request."""

import argparse
import pathlib
import re
import subprocess
import sys

TYPES = "build|chore|ci|docs|feat|fix|perf|refactor|revert|style|test"
HEADER = re.compile(rf"(?:{TYPES})(?:\([^\s()]+\))?!?: \S(?:.*\S)?")
EXAMPLE = "Use type(scope): description, for example fix(nova): restore media access"


def header_error(header):
    if any(ord(char) < 32 or ord(char) == 127 for char in header):
        return "the subject must be a single line without control characters"
    if not HEADER.fullmatch(header):
        return EXAMPLE
    return None


def message_error(message):
    lines = message.splitlines()
    error = header_error(lines[0] if lines else "")
    if error:
        return error
    if len(lines) > 1 and lines[1]:
        return "separate the subject from the body/footer with a blank line"
    return None


def git(*args):
    return subprocess.check_output(["git", *args], text=True)


def check_pr(title, base, head):
    # SHAs arrive as data, never shell code or arbitrary Git revision arguments.
    if not all(re.fullmatch(r"[0-9a-f]{40}", value) for value in (base, head)):
        raise ValueError("base and head must be full Git commit SHAs")
    errors = []
    if error := header_error(title):
        errors.append(f"PR title {title!r}: {error}")
    commits = git("rev-list", "--reverse", f"{base}..{head}").splitlines()
    if not commits:
        errors.append("The PR introduces no commits")
    for sha in commits:
        message = git("show", "-s", "--format=%B", sha)
        if error := message_error(message):
            subject = message.splitlines()[0] if message.splitlines() else ""
            errors.append(f"Commit {sha[:12]} {subject!r}: {error}")
    return errors, len(commits)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--message-file", type=pathlib.Path)
    parser.add_argument("--pr-title")
    parser.add_argument("--base")
    parser.add_argument("--head")
    args = parser.parse_args()
    if args.message_file:
        if any(value is not None for value in (args.pr_title, args.base, args.head)):
            parser.error("--message-file cannot be combined with PR arguments")
        # Git's own cleanup handles comments left by interactive commit editors.
        raw = args.message_file.read_text()
        message = subprocess.check_output(
            ["git", "stripspace", "--strip-comments"], input=raw, text=True
        )
        errors = [error] if (error := message_error(message)) else []
    else:
        if any(value is None for value in (args.pr_title, args.base, args.head)):
            parser.error("provide --message-file or all of --pr-title, --base, --head")
        try:
            errors, count = check_pr(args.pr_title, args.base, args.head)
        except (ValueError, subprocess.CalledProcessError) as error:
            print(f"Cannot validate commits: {error}", file=sys.stderr)
            return 1
        if not errors:
            print(f"PR title and all {count} commits follow Conventional Commits")
    for error in errors:
        print(error, file=sys.stderr)
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
