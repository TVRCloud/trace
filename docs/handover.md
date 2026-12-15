# Handover: work in flight

Read this first if you are picking up from another session, after [progress.md](progress.md) (project state, owner's rules, gotchas). This file covers only the work happening right now: what is done, what is running, what comes next. Update it after every step (commit, agent finished, owner decision), and empty the "In flight" part once the work ships.

Last updated: 2026-12-15

## Current task

Android loading layout shifts (owner, 2026-12-15). Audit in `docs/research/mobile-loading-shift-audit.md`.
- Step 0 (Sonnet agent, running): shared pieces in `lib/shared` (AsyncView reserves space during its delay, keep previous data on month/week change, skeleton rows matching real rows, ReservedSlot, OfflineBanner never pushes on start), `test/helpers/no_shift.dart`, rule in states.md.
- Next, 3 Sonnet agents in parallel on separate folders: A Home + Activity; B Accounts, Credit cards, Plan, Budgets; C Bills, Trends, Weekly recap, Review, Notifications, Settings, Update sheet. Each adds no-shift tests at 1x and 2x text.
- Then review, checks, commit on develop. Not shipped.
Done earlier today: web hide-balance eye on every money page (ba26aaa), Android month sheet line figures (d70b55d), both pushed.
Owner phone checks still open: v0.32.0 Transactions header, update sheet notes, dock, shared-card figures.

## Local testing

- The owner runs `pnpm dev`; the web app is at http://localhost:5173. Never start servers yourself.
- Local test account: `amegh2002+local@gmail.com`, admin in the local database. The owner knows the password; never write it in files or chat.
- Local sample data (3 accounts, 9 transactions) was added through the API in the browser.
- A second local-only account for Claude's UI checks (not admin; 3 accounts, 16 transactions, 3 budgets, 4 bills, a 50/30/20 split) has its email and password in `bruno/.env` (gitignored) as `TRACE_LOCAL_EMAIL` / `TRACE_LOCAL_PASSWORD`. Sign in through the in-app browser with them; never write the values anywhere else.
