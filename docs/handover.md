# Handover: work in flight

Read this first if you are picking up from another session, after [progress.md](progress.md) (project state, owner's rules, gotchas). This file covers only the work happening right now: what is done, what is running, what comes next. Update it after every step (commit, agent finished, owner decision), and empty the "In flight" part once the work ships.

Last updated: 2026-12-15

## Current task

Ship v0.32.0 (owner said "ship" 2026-12-15): Android Transactions header (one fixed control row and one fixed info line, no layout shift), update sheet notes shown in full inline as plain changes, minor dependency updates. Next: open the ship PR, wait for CI, owner merges; then check Deploy, Android APK and Release runs and record the release. Owner to check on a phone: Transactions keyboard and search mode, Android back, TalkBack, dark mode (qa-matrix rows 324 to 327), the update sheet's "See all changes", plus the v0.31.0 dock and shared-card figures.

## Local testing

- The owner runs `pnpm dev`; the web app is at http://localhost:5173. Never start servers yourself.
- Local test account: `amegh2002+local@gmail.com`, admin in the local database. The owner knows the password; never write it in files or chat.
- Local sample data (3 accounts, 9 transactions) was added through the API in the browser.
- A second local-only account for Claude's UI checks (not admin; 3 accounts, 16 transactions, 3 budgets, 4 bills, a 50/30/20 split) has its email and password in `bruno/.env` (gitignored) as `TRACE_LOCAL_EMAIL` / `TRACE_LOCAL_PASSWORD`. Sign in through the in-app browser with them; never write the values anywhere else.
