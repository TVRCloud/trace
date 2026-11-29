# 0006. The merged PR title decides the release version

Status: Superseded by 0007
Source: root `CLAUDE.md` ("Versioning", "Releases"); `.github/workflows/release.yml`; commits `e031ac4` (CLAUDE.md), `2a45caf` (PR #24, release race fix).

## Context
Every merge to `main` builds and publishes a release, and installed apps update
from it. Android compares only the build number after `+`, but humans need a
meaningful version name, and the choice must be explicit and reviewable.

## Decision
Version is `MAJOR.MINOR.PATCH+BUILD`. The build number rises by one on every
release. The version name comes from the merged PR's title prefix (`feat!:`
major, `feat:` minor, `fix:`, `perf:`, `refactor:` patch; `docs:`, `chore:`,
`ci:`, `test:`, `style:`, `build:` no release), overridable by a label. One PR,
one prefix; use the highest.

## Consequences
- Until the Release workflow reads titles, the version name changes only through a manual run; titles must still be correct. Update `CLAUDE.md` when the workflow changes.
- Do not merge another PR until the Release run is green; the workflow rebases the bump onto a mid-build merge (up to five tries) and the APK then lacks the later PR.
- Every release so far (builds 5 to 18) has version name `1.0.0`; see `CHANGELOG.md`.
- Never put a version number in a title, commit or branch name.
