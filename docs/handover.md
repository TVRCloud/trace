# Handover: work in flight

Read this first if you are picking up from another session, after [progress.md](progress.md) (project state, owner's rules, gotchas). This file covers only the work happening right now: what is done, what is running, what comes next. Update it after every step (commit, agent finished, owner decision), and empty the "In flight" part once the work ships.

Last updated: 2026-12-14

## Current task

Web UI fix round after v0.30.0 (owner: "a lot of bugs, huge layout shifts, too bad to work with; make sure UI is consistent"). Done and committed on develop (4 commits: layout shifts, then three consistency phases); checked in the in-app browser at 1440, 1280, 390 and 360 px and with a delayed API in Playwright at 1024/1440/1920. Shipped on request: PR #72 ("Release v0.30.1: No layout shifts, consistent web UI") is open; the owner merges it (merge commit). After merge: check the deploy and Sentry, then record the release.

## Local testing

- The owner runs `pnpm dev`; the web app is at http://localhost:5173. Never start servers yourself.
- Local test account: `amegh2002+local@gmail.com`, admin in the local database. The owner knows the password; never write it in files or chat.
- Local sample data (3 accounts, 9 transactions) was added through the API in the browser.
- A second local-only account for Claude's UI checks (not admin; 3 accounts, 16 transactions, 3 budgets, 4 bills, a 50/30/20 split) has its email and password in `bruno/.env` (gitignored) as `TRACE_LOCAL_EMAIL` / `TRACE_LOCAL_PASSWORD`. Sign in through the in-app browser with them; never write the values anywhere else.
