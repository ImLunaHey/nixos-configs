# Commit and PR conventions

- Every commit subject and PR title must follow the Conventional Commits policy
  in `CONTRIBUTING.md`, including documentation, maintenance and revert commits.
- Validate the PR title and all introduced commits with
  `scripts/check-conventional-commits.py` before requesting a merge. Renaming a
  PR does not fix invalid commit messages on its branch.
- Keep the validated Conventional Commit title as the squash-merge subject.
  Do not replace it with an unprefixed summary in a merge tool or dialog.
- Do not bypass the required `Conventional commits` check or repository rules.
