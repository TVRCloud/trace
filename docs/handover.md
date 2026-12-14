# Handover: work in flight

Read this first if you are picking up from another session, after [progress.md](progress.md) (project state, owner's rules, gotchas). This file covers only the work happening right now: what is done, what is running, what comes next. Update it after every step (commit, agent finished, owner decision), and empty the "In flight" part once the work ships.

Last updated: 2026-12-14

## Current task

v0.30.1 (PR #72) is merged; its deploy/Sentry check and release record are still to do.

Done (2026-12-14, on develop, not shipped): admin console redesign (figure band, filters in table headers, set column widths, shorter charts, App controls 48rem column) and wide lists (`app-page` 80rem cap, `ListRow` ledger `cells` from 48rem list width). Checked in Chrome at 1512px. Known gap: Bills group totals don't line up with amounts on rows that show Add and Skip. Phone width not re-checked in the browser (the window would not resize); below 48rem of list width the row is unchanged.

Committed 2026-12-14: shared owed per credit line (9e40191), fill width + Bills alignment (dfc4645). Android owed per card is an open item in progress.md (release pause).

In flight (two Sonnet agents, uncommitted):
- Transactions wide (owner: "feels too empty"): from xl a sticky aside (month spent/came in, where it went by category from overview byCategory) beside a denser ledger (no header line per day on wide lists).
- Sidebar (owner: "better arrangement, too bad now"): 2.25rem rows, unlabeled first group, Admin as one collapsible section (dropdown on the collapsed rail), group separators, fits 792px tall.
Then: Playwright responsive audit of every page at 360/768/1024/1440 (owner: "make all the UI proper responsive"), Sonnet fix round, commit.

## Local testing

- The owner runs `pnpm dev`; the web app is at http://localhost:5173. Never start servers yourself.
- Local test account: `amegh2002+local@gmail.com`, admin in the local database. The owner knows the password; never write it in files or chat.
- Local sample data (3 accounts, 9 transactions) was added through the API in the browser.
- A second local-only account for Claude's UI checks (not admin; 3 accounts, 16 transactions, 3 budgets, 4 bills, a 50/30/20 split) has its email and password in `bruno/.env` (gitignored) as `TRACE_LOCAL_EMAIL` / `TRACE_LOCAL_PASSWORD`. Sign in through the in-app browser with them; never write the values anywhere else.
