# Commit and pull request titles

Every PR title and every commit introduced by a PR must use Conventional Commits:

```text
type(scope): description
type!: breaking change description
type(scope)!: breaking change description
```

Scope and `!` are optional. Allowed types are `build`, `chore`, `ci`, `docs`,
`feat`, `fix`, `perf`, `refactor`, `revert`, `style`, and `test`. Use a nonempty
description and a single-line subject without leading or trailing whitespace.
Separate a commit body or footer from its subject with a blank line.

Examples: `fix(nova): restore media access`, `ci: enforce commit conventions`,
and `chore!: retire an obsolete host`.

Run `./scripts/install-hooks.sh` to install the commit-message hook (requires
Python 3) alongside README generation. CI checks the PR title and **all** commits
in the base-to-head range, including commits earlier than the tip. Existing base
history and GitHub's synthetic test merge commit are excluded. Title edits and
new commits trigger validation again.

Before requesting a merge, reword nonconforming commits with interactive rebase.
Use `revert: ...` for reverts; Git's default `Revert "..."`, `Merge ...`, `fixup!`
and `squash!` subjects do not pass. Rebase branches instead of introducing default
merge messages. Renaming only the PR is insufficient if its commits fail.

The required `Conventional commits` check protects `main`, including administrator
merges. Direct pushes, force pushes, and deletion of `main` are blocked. Squash
merging is the only enabled merge method and defaults to the validated PR title.
Keep that title when merging; changing a squash message in the merge dialog can
override GitHub's default. This repository does not support GitHub's native
commit-message rules: CI gates merges into `main`, and the installed hook rejects
invalid local commits. Feature-branch pushes are checked when they enter a PR.
Hooks and CI cannot prevent an administrator from deliberately changing repository
rules or a PR from proposing changes to the validation workflow itself; review
policy changes accordingly.
