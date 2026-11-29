# Docs index

Start here to find the right document. Rules for working in the repo are in
the root `CLAUDE.md`; setup and the contribution flow are in `CONTRIBUTING.md`.

| Doc | What it answers | When to read |
| --- | --- | --- |
| `feature-map.md` | Which directory and files hold a feature, its tests, and the web route or area it talks to | Before opening code for any change |
| Feature `CLAUDE.md` files (listed in `feature-map.md`) | What each file is for, who it talks to, non-obvious rules | Before editing a directory |
| `architecture.md` | Capture and upload pipeline, outbox, filter, Flutter side, outcome chips, design behaviour | Touching capture, upload, Home data or UI behaviour |
| `realtime.md` | SSE and polling flow, resource refresh table, battery rules | Touching `lib/core/realtime/` |
| `security.md` | Security controls, pre-upload checklist, known gaps | Touching storage, permissions, transport, lock |
| `updates.md` | How in-app update finds, verifies and installs a release, cleanup, manual QA U1 to U10 | Touching update code or release naming |
| `widgets.md` | What Android expects of a home screen widget, the four widgets this app ships and why, what it leaves out | Adding or changing a widget |
| `ios.md` | What runs on iPhone and iPad, where the key lives, how to install with a free Apple ID | Touching `ios/` or a platform check |
| `release.md` | Building, signing, sideloading, CI release, Play notes | Cutting or debugging a release |
| `design-system.md` | Tokens, components, rules, how to change them | Touching `lib/theme/` or `lib/shared/` |
| `qa-matrix.md` | Automated coverage and the manual device matrix | Adding a feature that needs a real phone |
| `adr/README.md` | Why key decisions were made, with an index of ADRs | Before reversing or questioning a design choice |
| `play/` | Privacy policy draft, Data safety answers, `RECEIVE_SMS` declaration | Only if publishing to Google Play (this build is sideload-only) |
| `../CHANGELOG.md` | What shipped in each release | Writing release notes |

## Reading order for newcomers

1. `../README.md`: what the app does, build and test commands.
2. `architecture.md`: how a message becomes a ledger entry.
3. `feature-map.md`: where everything lives.
4. The `CLAUDE.md` of the feature you will touch.
5. `design-system.md` if you change UI; `security.md` if you change storage or permissions.
6. `adr/README.md` for the decisions behind the above.
7. `../CONTRIBUTING.md` and root `../CLAUDE.md` before your first PR.

## Templates and agent tooling

- `docs/templates/`: feature CLAUDE.md, ADR and new-feature checklist templates.
- `.claude/commands/new-feature.md`, `.claude/commands/sync-docs.md`: slash commands to scaffold a feature and sync docs with a diff.
- `.claude/hooks/feature-docs-reminder.sh`: after an edit in a feature dir, reminds Claude to update that dir's CLAUDE.md.
- `.github/workflows/docs-check.yml`: CI runs the feature-docs check on every PR.
