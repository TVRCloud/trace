# Handover: work in flight

Read this first if you are picking up from another session, after [progress.md](progress.md) (project state, owner's rules, gotchas). This file covers only the work happening right now: what is done, what is running, what comes next. Update it after every step (commit, agent finished, owner decision), and empty the "In flight" part once the work ships.

Last updated: 2026-12-14

## Current task

v0.30.1 (PR #72) is merged; its deploy/Sentry check and release record are still to do.

Done (2026-12-14, on develop, not shipped): admin console redesign (figure band, filters in table headers, set column widths, shorter charts, App controls 48rem column) and wide lists (`app-page` 80rem cap, `ListRow` ledger `cells` from 48rem list width). Checked in Chrome at 1512px. Known gap: Bills group totals don't line up with amounts on rows that show Add and Skip. Phone width not re-checked in the browser (the window would not resize); below 48rem of list width the row is unchanged.

In flight (2026-12-14, two Sonnet agents, uncommitted):
- Shared owed: cards on one credit line net their balances, so owed totals, net worth parts, rows, card faces and the detail page show the line's figure (ADR 0028 amendment). Android under release pause: Dart places listed in progress.md for later.
- Bills: every row reserves the Add/Skip width on wide lists so amounts and group totals align.
- Right-side space (owner: "don't keep a huge space on the right"): app-page back to 110rem, no card caps; App controls and Settings fill the width in 2 columns.
- Then (owner: "make all the UI proper responsive"): Playwright screenshots of every page at 360/768/1024/1440 on the local check account, audit list, Sonnet fix round.
Next: browser-check Accounts, Home and Bills, run checks, commit.

## Local testing

- The owner runs `pnpm dev`; the web app is at http://localhost:5173. Never start servers yourself.
- Local test account: `amegh2002+local@gmail.com`, admin in the local database. The owner knows the password; never write it in files or chat.
- Local sample data (3 accounts, 9 transactions) was added through the API in the browser.
- A second local-only account for Claude's UI checks (not admin; 3 accounts, 16 transactions, 3 budgets, 4 bills, a 50/30/20 split) has its email and password in `bruno/.env` (gitignored) as `TRACE_LOCAL_EMAIL` / `TRACE_LOCAL_PASSWORD`. Sign in through the in-app browser with them; never write the values anywhere else.
