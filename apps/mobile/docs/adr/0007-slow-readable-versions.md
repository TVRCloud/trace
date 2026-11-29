# 0007. Nine builds per patch; minor and major only by label

Status: Accepted (supersedes 0006)
Source: root `CLAUDE.md` ("Versioning"); `scripts/release_bump.sh`; `.github/workflows/release.yml`; issue #155.

## Context
Under 0006 the PR title prefix picked the level, so every `feat:` moved the minor number and the version name raced ahead of how big the changes really were. The owner wants version names that are slow to change and easy to read. Android and the in-app update compare only the build number after `+`, so it must keep rising and cannot reset.

## Decision
Version is `MAJOR.MINOR.PATCH+BUILD`.
- BUILD rises by one on every release and never resets.
- PATCH rises after nine releases under one version name (`1.8.0` has nine builds, then `1.8.1`). The Release workflow counts the tags for the current name.
- MINOR rises only with a `minor` label, for a big update.
- MAJOR rises only with a `major` label, and only when the owner asks.
- `docs:`, `chore:`, `ci:`, `test:`, `style:`, `build:` titles and the `no-release` label skip the release.

## Consequences
- A title prefix never picks minor or major, so `feat!:` does nothing special.
- The patch number is a count of builds, not of fixes.
- The tag shape `vMAJOR.MINOR.PATCH+BUILD` is unchanged, so the backend and the in-app update need no change.
- Never put a version number in a title, commit or branch name.
