# Handover: work in flight

Read this first if you are picking up from another session, after [progress.md](progress.md) (project state, owner's rules, gotchas). This file covers only the work happening right now: what is done, what is running, what comes next. Update it after every step (commit, agent finished, owner decision), and empty the "In flight" part once the work ships.

Last updated: 2026-12-15

## Current task

None. Android Transactions header (option C round 2) is committed on develop, not shipped: one fixed control row (kind switch, Search, Filters with count; search turns the row into the field) and one fixed info line (month so far, recent searches, results, filter chips, capture log); Account and the capture log moved into the Filters sheet; 48 dp targets; no layout shift (test/activity_header_test.dart). Owner to check on a phone: keyboard and search mode, Android back, TalkBack, dark mode (qa-matrix rows 324 to 327), plus the v0.31.0 dock and shared-card figures.

## Local testing

- The owner runs `pnpm dev`; the web app is at http://localhost:5173. Never start servers yourself.
- Local test account: `amegh2002+local@gmail.com`, admin in the local database. The owner knows the password; never write it in files or chat.
- Local sample data (3 accounts, 9 transactions) was added through the API in the browser.
- A second local-only account for Claude's UI checks (not admin; 3 accounts, 16 transactions, 3 budgets, 4 bills, a 50/30/20 split) has its email and password in `bruno/.env` (gitignored) as `TRACE_LOCAL_EMAIL` / `TRACE_LOCAL_PASSWORD`. Sign in through the in-app browser with them; never write the values anywhere else.
