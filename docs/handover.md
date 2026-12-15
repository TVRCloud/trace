# Handover: work in flight

Read this first if you are picking up from another session, after [progress.md](progress.md) (project state, owner's rules, gotchas). This file covers only the work happening right now: what is done, what is running, what comes next. Update it after every step (commit, agent finished, owner decision), and empty the "In flight" part once the work ships.

Last updated: 2026-12-15

## Current task

Owner asked (2026-12-15): do the small cleanups, then fix loading layout shifts on every Android screen.
- In progress (Sonnet agents): Android Home month sheet shows card figures per shared line; web Hide balance eye in the page header on every money page.
- In progress (read-only audit): every Android screen's loading vs loaded layout, shift sources, ranked fix plan. Then Sonnet agents fix by folder, with a test that asserts key widgets keep their y from loading to loaded.
- Skipped on purpose: splitting long Android files (risk without user value right now).
Owner phone checks still open: v0.32.0 Transactions header, update sheet notes, dock, shared-card figures.

## Local testing

- The owner runs `pnpm dev`; the web app is at http://localhost:5173. Never start servers yourself.
- Local test account: `amegh2002+local@gmail.com`, admin in the local database. The owner knows the password; never write it in files or chat.
- Local sample data (3 accounts, 9 transactions) was added through the API in the browser.
- A second local-only account for Claude's UI checks (not admin; 3 accounts, 16 transactions, 3 budgets, 4 bills, a 50/30/20 split) has its email and password in `bruno/.env` (gitignored) as `TRACE_LOCAL_EMAIL` / `TRACE_LOCAL_PASSWORD`. Sign in through the in-app browser with them; never write the values anywhere else.
